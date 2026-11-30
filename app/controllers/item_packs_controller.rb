# How an item comes packed (ADR-026), from the item page.
class ItemPacksController < ApplicationController
  before_action -> { authorize!("items.manage") }
  before_action :set_item

  def create
    pack = @item.item_packs.build(organization: current_organization, name: params[:name], quantity: params[:quantity].to_s.delete(",").strip.presence,
                                  for_ordering: params[:for_ordering] == "1")
    if pack.save
      AuditEvent.record("item.pack_added", auditable: @item, data: { name: pack.name, quantity: pack.quantity.to_s("F"), for_ordering: pack.for_ordering? })
      redirect_to item_path(@item, anchor: "packs"), notice: "#{pack.label} added.", status: :see_other
    else
      redirect_to item_path(@item, anchor: "packs"), alert: pack.errors.full_messages.to_sentence, status: :see_other
    end
  end

  # Only which pack is used for ordering changes; to change a size, remove the pack and add it again.
  def update
    pack = @item.item_packs.find(params[:id])
    pack.update!(for_ordering: params[:for_ordering] == "1")
    AuditEvent.record("item.pack_updated", auditable: @item, data: { name: pack.name, for_ordering: pack.for_ordering? })
    notice = pack.for_ordering? ? "Purchase orders will use #{pack.label}." : "Purchase orders will use single #{@item.unit_label}."
    redirect_to item_path(@item, anchor: "packs"), notice:, status: :see_other
  end

  def destroy
    pack = @item.item_packs.find(params[:id])
    pack.destroy!
    AuditEvent.record("item.pack_removed", auditable: @item, data: { name: pack.name, quantity: pack.quantity.to_s("F") })
    redirect_to item_path(@item, anchor: "packs"), notice: "#{pack.name} removed. Its barcodes now count one at a time.", status: :see_other
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
    redirect_to item_path(@item), alert: "Restore this item to change its packs.", status: :see_other unless @item.active?
  end
end
