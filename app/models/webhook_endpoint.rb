# Outgoing webhooks to the customer's systems (Zapier, Make, ERP…).
class WebhookEndpoint < ApplicationRecord
  include TenantScoped

  EVENTS = {
    "stock.changed" => "Stock changed (any adjustment, move, receipt, count, check-out…)",
    "item.low_stock" => "Item fell to or below a minimum (for all locations or one), not covered by open orders",
    "stock_count.completed" => "A count was completed",
    "purchase_order.status_changed" => "A purchase order changed status",
    "adjustment_request.status_changed" => "A stock change was requested, approved, rejected or withdrawn",
    "checkout.overdue" => "A check-out became overdue"
  }.freeze

  encrypts :secret
  belongs_to :created_by, class_name: "User", optional: true
  has_many :deliveries, class_name: "WebhookDelivery", dependent: :delete_all

  validates :url, presence: true, length: { maximum: 2000 }
  validate :url_is_public_https
  validate { errors.add(:events, "choose at least one") if events.blank? }
  validate { errors.add(:events, "include unknown values") if (events - EVENTS.keys).any? }

  before_validation(on: :create) { self.secret ||= "whsec_#{SecureRandom.hex(24)}" }
  before_validation { self.events = Array(events).compact_blank.uniq }

  scope :active, -> { where(active: true) }
  scope :for_event, ->(event) { active.where("? = ANY(events)", event) }

  private

  def url_is_public_https
    uri = URI.parse(url.to_s)
    allowed_schemes = Rails.env.production? ? %w[https] : %w[https http]
    return errors.add(:url, "must start with https://") unless allowed_schemes.include?(uri.scheme) && uri.host.present?
    errors.add(:url, "must be a public address") unless Webhooks::SafeAddress.public_host?(uri.host)
  rescue URI::InvalidURIError
    errors.add(:url, "isn't a valid URL")
  end
end
