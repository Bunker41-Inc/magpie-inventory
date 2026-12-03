class ItemPhotosController < ApplicationController
  not_in_demo # ADR-046: everyone signed in to the demo account would see them
  before_action -> { authorize!("items.manage") }
  before_action :set_item

  def create
    kind = params[:kind] == "attachments" ? :attachments : :photos
    files = Array(params[:files]).compact_blank
    return redirect_to(item_path(@item), alert: "Choose a file to upload.", status: :see_other) if files.empty?

    # attach saves the item; when the files fail validation it saves nothing,
    # so no blob is stored or uploaded and there's nothing to clean up.
    if @item.public_send(kind).attach(files)
      AuditEvent.record("item.#{kind}_added", auditable: @item, data: { count: files.size })
      redirect_to item_path(@item), notice: kind == :photos ? "Photo added." : "File attached.", status: :see_other
    else
      redirect_to item_path(@item), alert: @item.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    attachment = ActiveStorage::Attachment.find_by!(id: params[:id], record: @item)
    attachment.purge_later
    AuditEvent.record("item.file_removed", auditable: @item, data: { filename: attachment.filename.to_s })
    redirect_to item_path(@item), notice: attachment.name == "photos" ? "Photo removed." : "File removed.", status: :see_other
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
  end
end
