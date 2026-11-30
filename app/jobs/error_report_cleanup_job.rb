# Deletes error reports for problems marked fixed once they're more than 90
# days old (SolidErrors.destroy_after), as the Privacy Policy says (ADR-037).
# solid_errors only tidies up on every hundredth error, which a quiet app may
# never reach, so this runs daily.
class ErrorReportCleanupJob < ApplicationJob
  queue_as :default

  def perform
    SolidErrors::Record.transaction do
      SolidErrors::Occurrence.where(error: SolidErrors::Error.resolved).where(created_at: ...SolidErrors.destroy_after.ago).delete_all
      SolidErrors::Error.resolved.where.missing(:occurrences).delete_all
    end
  end
end
