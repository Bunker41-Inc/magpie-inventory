class ExportsController < ApplicationController
  include ActiveStorage::Streaming
  before_action -> { authorize!("data.export") }

  def index
    @exports = current_organization.exports.where(user: current_user).recent.limit(50)
    @everything = Reports::Archive.available_to?(current_membership)
  end

  # Everything (Reports::Archive: the workbook, every record and every file) for people who can see the whole
  # organization; otherwise, or when asked for, the inventory workbook (Reports::FullExport) of what they can see.
  # Also offered before an organization is deleted.
  def create
    everything = params[:kind] != "full_inventory" && Reports::Archive.available_to?(current_membership)
    kind, format = everything ? %w[full_archive zip] : %w[full_inventory xlsx]
    export = current_organization.exports.create!(user: current_user, kind:, format:)
    ExportJob.perform_later(export)
    AuditEvent.record("data.full_export_requested", auditable: export)
    redirect_to exports_path, notice: "We're preparing your export. You'll get a notification when it's ready.", status: :see_other
  end

  def show
    export = current_organization.exports.where(user: current_user).find(params[:id])
    raise ActiveRecord::RecordNotFound unless export.completed? && export.file.attached? && !export.expired?
    AuditEvent.record("data.export_downloaded", auditable: export)
    response.headers["Cache-Control"] = "private, no-store"
    send_blob_stream(export.file.blob, disposition: :attachment)
  end
end
