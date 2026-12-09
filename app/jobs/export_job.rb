# Builds a report or full export file in the background. Re-checks the
# requester's permission at run time (it may have changed since queuing).
class ExportJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  CONTENT_TYPES = { "csv" => "text/csv", "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    "pdf" => "application/pdf", "zip" => "application/zip" }.freeze

  def perform(export)
    in_time_zone(organization: export.organization, user: export.user) { build(export) }
  end

  private

  def build(export)
    membership = export.user.membership_for(export.organization)
    return fail!(export, "You no longer have permission to export from this organization") unless membership&.can?("data.export")
    export.update!(status: "processing")
    slug = export.organization.slug

    count = nil
    io, filename =
      case export.kind
      when "full_archive"
        raise Authorization::NotAuthorized, "Exporting everything needs access to every place and to costs" unless Reports::Archive.available_to?(membership)
        tempfile = Tempfile.new([ "export", ".zip" ], binmode: true)
        Reports::Archive.new(export.organization).write(tempfile.path)
        [ File.open(tempfile.path, "rb"), "#{slug}-everything-#{Date.current}.zip" ]
      when "full_inventory"
        [ StringIO.new(Reports::FullExport.new(export.organization, membership:).xlsx), "#{slug}-inventory-#{Date.current}.xlsx" ]
      else
        report = Reports.find(export.kind).build(organization: export.organization, membership:, filters: export.filters)
        raise Authorization::NotAuthorized unless membership.can?(report.report_class.permission)
        count = report.count
        [ StringIO.new(Reports::Exporter.new(report).public_send(export.format)), "#{report.file_key}-#{Date.current}.#{export.format}" ]
      end

    export.file.attach(io:, filename:, content_type: CONTENT_TYPES.fetch(export.format))
    export.update!(status: "completed", row_count: count, completed_at: Time.current, expires_at: 7.days.from_now)
    Alerts::Notifier.deliver(organization: export.organization, users: [ export.user ], kind: "import_export",
                             title: "Your export is ready: #{export.title}", url_path: "/exports")
  rescue StandardError => e
    fail!(export, e.message)
    raise unless e.is_a?(Authorization::NotAuthorized)
  ensure
    io.close if io.is_a?(File)
    tempfile&.close!
  end

  def fail!(export, message)
    export.update!(status: "failed", error: message.to_s.first(500))
  end
end
