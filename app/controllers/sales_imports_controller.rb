# Sales from a till system (ADR-034): upload its items-sold export, see what
# matched, then take it off stock. Needs Import data and Change stock.
class SalesImportsController < ApplicationController
  not_in_demo :create, :apply # ADR-046: as imports
  before_action -> { authorize!("data.import") }
  before_action -> { authorize!("stock.adjust") }
  before_action :set_import, only: %i[show apply]

  def index
    @imports = current_organization.sales_imports.recent.includes(:user, :location).limit(50)
  end

  def new
    @locations = locations
    @location = current_organization.main_location(current_membership.visible_locations.active)
  end

  def create
    @locations = locations
    @location = @locations.find { |l| l.id == params[:location_id].to_i }
    import = Sales::Parse.call(organization: current_organization, membership: current_membership, file: params[:file], location: @location)
    AuditEvent.record("sales_import.uploaded", auditable: import, data: { filename: import.filename, lines: import.lines.size })
    redirect_to sales_import_path(import), status: :see_other
  rescue Sales::Parse::Error, Imports::Reader::Error => e
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_content
  end

  def show
    @items = current_organization.items.where(id: @import.lines.map { |l| l["item_id"] }).includes(:unit).index_by(&:id)
    @places = current_organization.locations.where(id: @import.lines.map { |l| l["location_id"] }).index_by(&:id)
    @on_hand = StockLevel.where(organization: current_organization, item_id: @items.keys, location_id: @places.keys)
                         .group(:item_id, :location_id).sum(:quantity)
  end

  def apply
    Sales::Apply.call(@import, membership: current_membership)
    failed = @import.failed_lines.size
    AuditEvent.record("sales_import.applied", auditable: @import, data: { lines: @import.lines.size, failed: })
    message = failed.zero? ? "Sales taken off stock." : "Sales taken off stock, except #{helpers.pluralize(failed, 'line')}: see below."
    redirect_to sales_import_path(@import), (failed.zero? ? :notice : :alert) => message, status: :see_other
  end

  private

  def set_import = @import = current_organization.sales_imports.find(params[:id])
  def locations = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
end
