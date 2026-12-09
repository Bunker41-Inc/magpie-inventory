class DailyAlertsJob < ApplicationJob
  queue_as :default

  def perform
    Organization.find_each do |organization|
      # "Today", and the dates in what it says, are the organization's: one alert is shared by everyone it's for.
      in_time_zone(organization:) { Alerts::Evaluator.daily(organization) }
    rescue StandardError => e
      Rails.error.report(e, context: { organization_id: organization.id })
    end
  end
end
