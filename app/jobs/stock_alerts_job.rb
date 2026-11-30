class StockAlertsJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(organization_id, item_ids)
    Alerts::Evaluator.check_stock(Organization.find(organization_id), item_ids)
  end
end
