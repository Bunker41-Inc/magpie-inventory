# After every committed stock change, re-evaluate low/out-of-stock alerts for
# the affected items in the background, and their usage rates when the change
# used, wrote off, brought back or reversed stock (ADR-078).
ActiveSupport::Notifications.subscribe("stock_posted.inventory") do |*, payload|
  StockAlertsJob.perform_later(payload[:organization_id], payload[:item_ids])
  if (Array(payload[:reasons]) & Inventory::Forecast::CHANGES_RATE).any?
    UsageRatesJob.perform_later(payload[:organization_id], payload[:item_ids])
  end
  if WebhookEndpoint.where(organization_id: payload[:organization_id]).for_event("stock.changed").exists?
    StockWebhookJob.perform_later(payload[:organization_id], payload[:stock_transaction_id])
  end
end
