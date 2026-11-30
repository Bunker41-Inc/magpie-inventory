class WebhookDelivery < ApplicationRecord
  include TenantScoped

  belongs_to :webhook_endpoint
  scope :recent, -> { order(created_at: :desc) }
end
