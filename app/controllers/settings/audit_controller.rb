module Settings
  # Security & audit (ADR-069): the audit log and user activity, moved here from Reports with the same filters, saved
  # views, downloads and permissions (view reports, and view the audit log and user activity).
  class AuditController < BaseController
    include ReportPages
    before_action -> { authorize!("reports.view") }

    def log = show_report(Reports::AuditLog, template: "settings/audit/show")
    def activity = show_report(Reports::UserActivity, template: "settings/audit/show")
  end
end
