require "csv"

class ImportsController < ApplicationController
  not_in_demo :create # ADR-046: everyone signed in to the demo account would see the file and what it adds
  before_action -> { authorize!("data.import") }
  before_action :set_import, only: %i[show update start errors]

  def index
    @imports = current_organization.imports.includes(:user).recent.limit(50)
  end

  def new; end

  def create
    @import = Imports::Ingest.call(organization: current_organization, user: current_user, file: params[:file])
    AuditEvent.record("import.uploaded", auditable: @import, data: { filename: @import.filename, rows: @import.row_count })
    redirect_to import_path(@import)
  rescue Imports::Reader::Error => e
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_content
  end

  def show
    # A check from before items or places changed would show "Add" for an item that now exists:
    # check again first, so the preview is what will happen.
    Imports::Validate.call(@import) if checked_before_changes? && @import.row_count <= RECHECK_ON_VIEW_LIMIT
    @preview = @import.rows.order(:row_number).limit(50) if @import.status == "validated"
    @samples = @import.rows.limit(3).pluck(:data) if @import.status == "uploaded"
  end

  # Saves the mapping and options, then validates every row.
  def update
    raise Authorization::NotAuthorized, "This import already started" unless @import.status.in?(%w[uploaded validated])
    mapping = params.fetch(:mapping, {}).to_unsafe_h.select { |_, v| v.present? }.transform_values(&:to_s)
    location_id = current_membership.visible_locations.find_by(id: params[:default_location_id])&.id
    @import.update!(mapping:, options: @import.options.merge(
      "match_by" => params[:match_by].presence_in(%w[sku barcode name]) || "sku",
      "update_existing" => params[:update_existing] == "1", "update_quantities" => params[:update_quantities] == "1",
      "default_location_id" => location_id
    ))
    Imports::Validate.call(@import)
    redirect_to import_path(@import), status: :see_other
  rescue ArgumentError => e
    redirect_to import_path(@import), alert: e.message, status: :see_other
  end

  def start
    raise Authorization::NotAuthorized unless can?("items.manage")
    return redirect_to(import_path(@import), alert: "Nothing valid to import.", status: :see_other) if @import.valid_count.zero?
    if @import.status == "validated" && checked_before_changes?
      Imports::Validate.call(@import)
      return redirect_to(import_path(@import), notice: "Items or places changed since the file was checked, so it was checked again. Look over the preview, then import.", status: :see_other)
    end
    if @import.status == "validated"
      @import.update!(status: "importing")
      ImportJob.perform_later(@import)
      AuditEvent.record("import.started", auditable: @import, data: { rows: @import.valid_count })
    end
    redirect_to import_path(@import), status: :see_other
  end

  def errors
    csv = CSV.generate do |out|
      out << [ "Row", "Status", "Problems", *@import.headers ]
      @import.rows.where(status: %w[invalid failed skipped]).find_each { |r| out << [ r.row_number, r.status, r.row_errors.join("; "), *r.data ].map { |v| Counts::Report.sanitize(v.to_s) } }
    end
    send_data csv, filename: "import-#{@import.id}-problems.csv", type: "text/csv"
  end

  def template
    headers = [ "Name", "SKU", "Quantity", "Unit", "Location", "Folder", "Category", "Tags", "Min quantity", "Reorder quantity", "Cost", "Price", "Barcode", "Vendor", "Description", "Notes" ] +
              current_organization.custom_field_definitions.active.ordered.map(&:name)
    example = [ "Safety glasses", "SG-100", "24", "Each", "Warehouse > Shelf A", "Safety gear", "PPE", "eye, safety", "10", "50", "4.25", "8.00", "012345678905", "Acme Supply", "Clear lens", "" ]
    send_data CSV.generate { |csv| csv << headers; csv << example }, filename: "import-template.csv", type: "text/csv"
  end

  private

  def set_import = @import = current_organization.imports.find(params[:id])

  RECHECK_ON_VIEW_LIMIT = 5_000

  def checked_before_changes?
    return false unless @import.status == "validated"
    checked = @import.updated_at
    current_organization.items.where(updated_at: checked..).exists? || current_organization.locations.where(updated_at: checked..).exists?
  end
end
