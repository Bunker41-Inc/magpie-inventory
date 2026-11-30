# Minimum and reorder quantity for one item at one location (ADR-025), from
# the item page. Setting one for a location that already has one changes it.
class ReorderLevelsController < ApplicationController
  before_action -> { authorize!("items.manage") }
  before_action :set_item

  def create
    location = current_organization.locations.active.find(params[:location_id])
    authorize!("items.manage", location:)
    save @item.reorder_levels.find_or_initialize_by(organization: current_organization, location:)
  end

  def update
    level = @item.reorder_levels.find(params[:id])
    authorize!("items.manage", location: level.location)
    save level
  end

  def destroy
    level = @item.reorder_levels.find(params[:id])
    authorize!("items.manage", location: level.location)
    level.destroy!
    AuditEvent.record("item.minimum_removed", auditable: @item, data: { location_id: level.location_id, location: level.location.path_name })
    redirect_to item_path(@item, anchor: "minimums"), notice: "Minimum removed for #{level.location.name}.", status: :see_other
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
    redirect_to item_path(@item), alert: "Restore this item to change its minimums.", status: :see_other unless @item.active?
  end

  def save(level)
    level.assign_attributes(min_quantity: number(:min_quantity), reorder_quantity: number(:reorder_quantity))
    if level.save
      AuditEvent.record("item.minimum_set", auditable: @item, data: { location_id: level.location_id, location: level.location.path_name,
                                                                  changes: level.saved_changes.slice("min_quantity", "reorder_quantity") })
      redirect_to item_path(@item, anchor: "minimums"), notice: "Minimum saved for #{level.location.name}.", status: :see_other
    else
      redirect_to item_path(@item, anchor: "minimums"), alert: level.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def number(key) = params[key].to_s.delete(",").strip.presence
end
