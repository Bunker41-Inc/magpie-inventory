# Remembers processed webhook event ids so a replayed or retried delivery is
# applied once.
class ProcessedWebhookEvent < ApplicationRecord
  def self.first_time?(provider, event_id)
    create!(provider:, event_id:, created_at: Time.current)
    true
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
