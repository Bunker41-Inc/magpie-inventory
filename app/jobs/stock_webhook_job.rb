class StockWebhookJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(organization_id, stock_transaction_id)
    organization = Organization.find(organization_id)
    txn = organization.stock_transactions.includes(:stock_movements).find(stock_transaction_id)
    Webhooks.publish(organization, "stock.changed", Api::V1::Serializers.transaction(txn))
  end
end
