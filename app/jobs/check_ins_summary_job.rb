# Each morning: new organizations, how far each has got, and the check-ins that went out, to the support address
# (ADR-098). Nothing is sent on a day with nothing to say.
class CheckInsSummaryJob < ApplicationJob
  queue_as :default

  def perform
    return unless CheckIns.enabled?
    summary = CheckIns::Summary.new
    CheckInMailer.with(summary:).summary.deliver_now if summary.any?
  end
end
