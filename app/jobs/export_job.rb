# Builds a report or full export file in the background. Re-checks the
# requester's permission at run time (it may have changed since queuing).
class ExportJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(export)
    membership = export.user.membership_for(export.organization)
    return fail!(export, "You no longer have permission to export from this organization") unless membership&.can?("data.export")
    export.update!(status: "processing")

    data, count, filename =
      if export.kind == "full_inventory"
        [ Reports::FullExport.new(export.organization, membership:).xlsx, nil, "#{export.organization.slug}-inventory-#{Date.current}.xlsx" ]
      else
        report = Reports.find(export.kind).new(organization: export.organization, membership:, filters: export.filters)
        raise Authorization::NotAuthorized unless membership.can?(report.class.permission)
        exporter = Reports::Exporter.new(report)
        [ exporter.public_send(export.format), report.count, "#{export.kind}-#{Date.current}.#{export.format}" ]
      end

    content_type = { "csv" => "text/csv", "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "pdf" => "application/pdf" }.fetch(export.format)
    export.file.attach(io: StringIO.new(data), filename:, content_type:)
    export.update!(status: "completed", row_count: count, completed_at: Time.current, expires_at: 7.days.from_now)
    Alerts::Notifier.deliver(organization: export.organization, users: [ export.user ], kind: "import_export",
                             title: "Your export is ready: #{export.title}", url_path: "/exports")
  rescue StandardError => e
    fail!(export, e.message)
    raise unless e.is_a?(Authorization::NotAuthorized)
  end

  private

  def fail!(export, message)
    export.update!(status: "failed", error: message.to_s.first(500))
  end
end
