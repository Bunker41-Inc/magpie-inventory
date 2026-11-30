class ReportsController < ApplicationController
  before_action -> { authorize!("reports.view") }
  SYNC_EXPORT_LIMIT = 2000

  def index
    @reports = Reports.registry.select { |_, klass| can?(klass.permission) }.group_by { |_, klass| klass.group }
    @saved = current_organization.saved_reports.visible_to(current_user).order(:name)
  end

  def show
    klass = Reports.find(params[:id]) or raise ActiveRecord::RecordNotFound
    authorize!(klass.permission)
    @saved_report = current_organization.saved_reports.visible_to(current_user).find(params[:saved]) if params[:saved].present?
    filters = @saved_report ? @saved_report.filters.merge(filter_params.compact_blank) : filter_params
    @report = klass.new(organization: current_organization, membership: current_membership, filters:)

    respond_to do |format|
      format.html do
        @rows = @report.rows(limit: Reports::Base::PREVIEW_LIMIT)
        @total = @report.count
      end
      %i[csv xlsx pdf].each do |fmt|
        format.public_send(fmt) { export(fmt) }
      end
    end
  end

  private

  def filter_params = params.permit(*Reports::Base::FILTERS).to_h

  # Small exports download immediately; larger ones are built in the background.
  def export(format)
    authorize!("data.export")
    if @report.count > SYNC_EXPORT_LIMIT
      export = current_organization.exports.create!(user: current_user, kind: params[:id], format: format.to_s, filters: @report.filters)
      ExportJob.perform_later(export)
      redirect_to exports_path, notice: "That's a big one — we're preparing it and will notify you when it's ready.", status: :see_other
    else
      exporter = Reports::Exporter.new(@report)
      AuditEvent.record("report.exported", data: { report: params[:id], format:, filters: @report.filters })
      types = { csv: "text/csv", xlsx: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", pdf: "application/pdf" }
      send_data exporter.public_send(format), filename: "#{params[:id]}-#{Date.current}.#{format}", type: types[format], disposition: format == :pdf ? "inline" : "attachment"
    end
  end
end
