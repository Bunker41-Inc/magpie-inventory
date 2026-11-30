class DailyAlertsJob < ApplicationJob
  queue_as :default

  def perform
    Organization.find_each do |organization|
      Alerts::Evaluator.daily(organization)
    rescue StandardError => e
      Rails.error.report(e, context: { organization_id: organization.id })
    end
  end
end
