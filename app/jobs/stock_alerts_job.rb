class StockAlertsJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(organization_id, item_ids)
    organization = Organization.find(organization_id)
    in_time_zone(organization:) { Alerts::Evaluator.check_stock(organization, item_ids) }
  end
end
