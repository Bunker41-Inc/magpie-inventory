class ExportsController < ApplicationController
  include ActiveStorage::Streaming
  before_action -> { authorize!("data.export") }

  def index
    @exports = current_organization.exports.where(user: current_user).recent.limit(50)
  end

  # Full inventory export (also offered before closing an account).
  def create
    export = current_organization.exports.create!(user: current_user, kind: "full_inventory", format: "xlsx")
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
