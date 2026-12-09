# Tells people about new alerts, one line per kind (Alerts::Summary, ADR-079), for every organization with alerts no
# summary has covered yet. Runs every ten minutes; each organization's quiet hours are its own.
class AlertSummaryJob < ApplicationJob
  queue_as :default

  def perform
    Organization.where(id: Alert.open.where(notified_at: nil).select(:organization_id)).find_each do |organization|
      in_time_zone(organization:) { Alerts::Summary.deliver(organization) }
    rescue StandardError => e
      Rails.error.report(e, context: { organization_id: organization.id })
    end
  end
end
