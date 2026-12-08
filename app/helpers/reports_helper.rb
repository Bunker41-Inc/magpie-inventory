module ReportsHelper
  # Where a report is: Reports, or Settings › Security & audit for the audit log and user activity (ADR-069).
  def report_page_path(key, params = {})
    case key.to_s
    when "audit_log" then settings_audit_log_path(params)
    when "user_activity" then settings_user_activity_path(params)
    else report_path(key, params)
    end
  end
end
