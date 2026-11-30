# Serial numbers for a serialized item. Status and location are owned by the
# ledger; here people can register serials (not yet in stock) and edit
# condition, warranty and maintenance details.
class ItemUnitsController < ApplicationController
  before_action :set_item
  before_action -> { authorize!("items.manage") }, except: :index

  def index
    @units = @item.item_units.includes(:location)
  end

  def new
    @unit = @item.item_units.build
  end

  def create
    @unit = @item.item_units.build(unit_params.merge(organization: current_organization, status: "retired"))
    if @unit.save
      AuditEvent.record("item_unit.created", auditable: @item, data: { serial: @unit.serial_number })
      redirect_to item_serials_path(@item), notice: "Serial #{@unit.serial_number} registered. Add it to stock with Update stock."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @unit = @item.item_units.find(params[:id])
  end

  def update
    @unit = @item.item_units.find(params[:id])
    if @unit.update(unit_params.except(:serial_number))
      AuditEvent.record_changes("item_unit.updated", @unit)
      redirect_to item_serials_path(@item), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
    raise ActiveRecord::RecordNotFound unless @item.serialized?
  end

  def unit_params
    params.expect(item_unit: %i[serial_number condition acquired_on warranty_expires_on maintenance_due_on maintenance_interval_days notes])
  end
end
