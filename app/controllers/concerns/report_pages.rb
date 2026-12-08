# Shows a report (in the view and with the filters asked for, or a saved view's) and sends its downloads. Used by
# Reports, and by Settings for the audit log and user activity (ADR-069).
module ReportPages
  extend ActiveSupport::Concern

  SYNC_EXPORT_LIMIT = 2000

  private

  def show_report(klass, template: nil)
    authorize!(klass.permission)
    @saved_report = current_organization.saved_reports.visible_to(current_user).find(params[:saved]) if params[:saved].present?
    filters = @saved_report ? @saved_report.filters.merge(report_filter_params.compact_blank) : report_filter_params
    @report = klass.build(organization: current_organization, membership: current_membership, filters:)

    respond_to do |format|
      format.html do
        @rows = @report.rows(limit: Reports::Base::PREVIEW_LIMIT)
        @total = @report.count
        render template if template
      end
      %i[csv xlsx pdf].each do |fmt|
        format.public_send(fmt) { export_report(fmt) }
      end
    end
  end

  def report_filter_params = params.permit(*Reports::Base::FILTERS).to_h

  # Small exports download immediately; larger ones are built in the background.
  def export_report(format)
    authorize!("data.export")
    if @report.count > SYNC_EXPORT_LIMIT
      export = current_organization.exports.create!(user: current_user, kind: @report.key, format: format.to_s, filters: @report.filters)
      ExportJob.perform_later(export)
      redirect_to exports_path, notice: "That's a big one — we're preparing it and will notify you when it's ready.", status: :see_other
    else
      exporter = Reports::Exporter.new(@report)
      AuditEvent.record("report.exported", data: { report: @report.key, format:, filters: @report.filters })
      types = { csv: "text/csv", xlsx: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", pdf: "application/pdf" }
      send_data exporter.public_send(format), filename: "#{@report.file_key}-#{Date.current}.#{format}", type: types[format], disposition: format == :pdf ? "inline" : "attachment"
    end
  end
end
