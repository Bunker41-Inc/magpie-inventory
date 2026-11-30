# After every committed stock change, re-evaluate low/out-of-stock alerts for
# the affected items in the background.
ActiveSupport::Notifications.subscribe("stock_posted.inventory") do |*, payload|
  StockAlertsJob.perform_later(payload[:organization_id], payload[:item_ids])
  if WebhookEndpoint.where(organization_id: payload[:organization_id]).for_event("stock.changed").exists?
    StockWebhookJob.perform_later(payload[:organization_id], payload[:stock_transaction_id])
  end
end
