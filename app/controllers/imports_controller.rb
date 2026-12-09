require "csv"

class ImportsController < ApplicationController
  not_in_demo :create, :start # ADR-046: everyone signed in to the demo account would see the file and what it adds or takes off
  before_action -> { authorize!("data.import") }
  before_action :set_import, only: %i[show update start errors]
  # A sales import (ADR-068) takes stock off, so it also needs Change stock.
  before_action -> { authorize!("stock.adjust") if @import.sales? }, only: %i[show update start errors]

  def index
    @imports = current_organization.imports.includes(:user).recent.limit(50)
    @imports = @imports.where(kind: "items") unless can?("stock.adjust")
  end

  def new
    @kind = params[:kind] == "sales" && sales_offered? ? "sales" : "items"
  end

  def create
    @kind = params[:kind] == "sales" ? "sales" : "items"
    authorize!("stock.adjust") if @kind == "sales"
    @import = Imports::Ingest.call(organization: current_organization, user: current_user, file: params[:file], kind: @kind)
    AuditEvent.record("import.uploaded", auditable: @import, data: { filename: @import.filename, rows: @import.row_count, kind: @import.kind })
    redirect_to import_path(@import)
  rescue Imports::Reader::Error => e
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_content
  end

  def show
    # A check from before items or places changed would show "Add" for an item that now exists:
    # check again first, so the preview is what will happen.
    Imports::Validate.call(@import) if checked_before_changes? && @import.row_count <= RECHECK_ON_VIEW_LIMIT
    @samples = @import.rows.limit(3).pluck(:data) if @import.status == "uploaded"
    if @import.sales?
      sales_lines unless @import.status == "uploaded"
    elsif @import.status == "validated"
      @preview = @import.rows.order(:row_number).limit(50)
    end
  end

  # Saves the mapping and options, then validates every row.
  def update
    raise Authorization::NotAuthorized, "This import already started" unless @import.status.in?(%w[uploaded validated])
    mapping = params.fetch(:mapping, {}).to_unsafe_h.select { |_, v| v.present? }.transform_values(&:to_s)
    if @import.sales?
      # Where these were sold: one of the places this person can change stock at.
      location_id = sales_locations.find { |l| l.id == params[:default_location_id].to_i }&.id
      @import.update!(mapping:, options: @import.options.merge("default_location_id" => location_id))
    else
      location_id = current_membership.visible_locations.find_by(id: params[:default_location_id])&.id
      @import.update!(mapping:, options: @import.options.merge(
        "match_by" => params[:match_by].presence_in(%w[sku barcode name]) || "sku",
        "update_existing" => params[:update_existing] == "1", "update_quantities" => params[:update_quantities] == "1",
        # Only on the form once the file has containers with a count in them (Imports::Units).
        "packs_from_units" => params.key?(:packs_from_units) ? params[:packs_from_units] == "1" : @import.option(:packs_from_units) != false,
        "default_location_id" => location_id
      ))
    end
    Imports::Validate.call(@import)
    redirect_to import_path(@import), status: :see_other
  rescue ArgumentError => e
    redirect_to import_path(@import), alert: e.message, status: :see_other
  end

  # Imports the checked rows, or takes a sales import off stock. A sales import that finished with lines that couldn't
  # be taken off can be started again: only those lines are tried.
  def start
    raise Authorization::NotAuthorized unless can?(@import.sales? ? "stock.adjust" : "items.manage")
    return redirect_to(import_path(@import), alert: (@import.sales? ? "Nothing in this file matched an item." : "Nothing valid to import."), status: :see_other) if @import.valid_count.zero?
    if @import.status == "validated" && checked_before_changes?
      Imports::Validate.call(@import)
      return redirect_to(import_path(@import), notice: "Items or places changed since the file was checked, so it was checked again. Look over the preview, then import.", status: :see_other)
    end
    if @import.status == "validated" || (@import.sales? && @import.finished?)
      @import.update!(status: "importing", options: @import.sales? ? @import.options.merge("applied_by_id" => current_user.id) : @import.options)
      ImportJob.perform_later(@import)
      AuditEvent.record("import.started", auditable: @import, data: { rows: @import.valid_count })
    end
    redirect_to import_path(@import), status: :see_other
  end

  def errors
    csv = CSV.generate do |out|
      out << [ "Row", "Status", "Problems", *@import.headers ]
      # A sales import's skipped rows had nothing sold, or were taken off stock by an earlier upload of the file.
      @import.rows.where(status: @import.sales? ? %w[invalid failed] : %w[invalid failed skipped]).find_each { |r| out << [ r.row_number, r.status, r.row_errors.join("; "), *r.data ].map { |v| Counts::Report.sanitize(v.to_s) } }
    end
    send_data csv, filename: "import-#{@import.id}-problems.csv", type: "text/csv"
  end

  def template
    headers = [ "Name", "SKU", "Quantity", "Unit", "Location", "Category", "Tags", "Min quantity", "Reorder quantity", "Cost", "Price", "Barcode", "Vendor", "Description", "Notes" ] +
              current_organization.custom_field_definitions.active.ordered.map(&:name)
    example = [ "Safety glasses", "SG-100", "24", "Each", "Warehouse > Shelf A", "Safety gear > Eye protection", "eye, safety", "10", "50", "4.25", "8.00", "012345678905", "Acme Supply", "Clear lens", "" ]
    send_data CSV.generate { |csv| csv << headers; csv << example }, filename: "import-template.csv", type: "text/csv"
  end

  private

  def set_import = @import = current_organization.imports.find(params[:id])

  # Sales or usage (ADR-068) is offered where the business sells over a counter (ADR-062), and from a link that asks for it.
  def sales_offered? = can?("stock.adjust") && (current_organization.sells_over_a_counter? || params[:kind] == "sales")
  helper_method :sales_offered?

  def sales_locations
    @sales_locations ||= current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
  end
  helper_method :sales_locations

  # A sales import's lines (each item and place), with what's on hand there now, and the rows that didn't match.
  def sales_lines
    @lines = Imports::Sales::Lines.new(@import)
    @items = current_organization.items.where(id: @lines.map(&:item_id)).includes(:unit).index_by(&:id)
    @places = current_organization.locations.where(id: @lines.map(&:location_id)).index_by(&:id)
    @on_hand = StockLevel.where(organization: current_organization, item_id: @items.keys, location_id: @places.keys)
                         .group(:item_id, :location_id).sum(:quantity)
    @unmatched = @import.rows.where(status: "invalid").limit(500)
  end

  RECHECK_ON_VIEW_LIMIT = 5_000

  # Not for a sales import: it takes off the lines its preview showed, as the separate sales import did (Check again
  # matches it afresh). Every sale changes stock, and with it the items' updated_at, so a busy shop would be stopped.
  def checked_before_changes?
    return false unless @import.status == "validated" && !@import.sales?
    checked = @import.updated_at
    current_organization.items.where(updated_at: checked..).exists? || current_organization.locations.where(updated_at: checked..).exists?
  end
end
