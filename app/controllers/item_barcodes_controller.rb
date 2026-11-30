class ItemBarcodesController < ApplicationController
  before_action -> { authorize!("items.manage") }
  before_action :set_item

  def create
    pack = @item.item_packs.find(params[:item_pack_id]) if params[:item_pack_id].present?
    barcode = @item.item_barcodes.build(organization: current_organization, value: params[:value], symbology: params[:symbology].presence, item_pack: pack)
    if barcode.save
      AuditEvent.record("item.barcode_added", auditable: @item, data: { value: barcode.value, pack: pack&.name }.compact)
      redirect_to item_path(@item), notice: "Barcode added.", status: :see_other
    else
      redirect_to item_path(@item), alert: barcode.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    barcode = @item.item_barcodes.find(params[:id])
    barcode.destroy!
    AuditEvent.record("item.barcode_removed", auditable: @item, data: { value: barcode.value })
    redirect_to item_path(@item), notice: "Barcode removed.", status: :see_other
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
  end
end
