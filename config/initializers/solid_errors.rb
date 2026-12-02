# Error tracking in our own database (ADR-037). Errors from requests and jobs
# are stored in the solid_errors tables (primary database) and staff read them
# at /support/errors. Nothing is sent to an outside service. Request params
# and job arguments aren't recorded (the gem's default); each report carries
# the user and organization ids (ApplicationController#set_error_context).
SolidErrors.base_controller_class = "StaffController"

# Reports for fixed problems are deleted once they're more than 90 days old
# (ErrorReportCleanupJob, daily); the Privacy Policy says so.
SolidErrors.destroy_after = 90.days

# Optional email for each new error: SOLIDERRORS_SEND_EMAILS=true and
# SOLIDERRORS_EMAIL_TO=<address>. Off by default. Only when an error is new, or
# back after being marked fixed: the gem's default emails every occurrence, so
# one broken page hit in a loop would flood the inbox and the mail allowance.
SolidErrors.email_every_occurrence = false
Rails.application.config.after_initialize do
  SolidErrors.email_from = Brand.mailer_from if ENV["SOLIDERRORS_EMAIL_FROM"].blank?
  SolidErrors.email_subject_prefix = "[#{Brand.name}]" if ENV["SOLIDERRORS_EMAIL_SUBJECT_PREFIX"].blank?
end
