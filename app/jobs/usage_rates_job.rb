# How fast items are used (ADR-078), worked out again from the ledger: every organization's every item each night
# (config/recurring.yml), or one organization's items after a stock change that uses, writes off or reverses them
# (config/initializers/ledger_subscribers.rb).
class UsageRatesJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(organization_id = nil, item_ids = nil)
    return Inventory::Forecast.refresh!(Organization.find(organization_id), item_ids:) if organization_id
    Organization.find_each do |organization|
      Inventory::Forecast.refresh!(organization)
    rescue StandardError => e
      Rails.error.report(e, context: { organization_id: organization.id })
    end
  end
end
