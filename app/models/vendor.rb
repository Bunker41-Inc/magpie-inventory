class Vendor < ApplicationRecord
  include TenantScoped
  include Archivable

  has_many :items, dependent: :nullify

  normalizes :email, with: ->(e) { e.to_s.strip.downcase.presence }

  validates :name, presence: true, length: { maximum: 120 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :website, format: { with: %r{\Ahttps?://[^\s]+\z}i, message: "must start with http:// or https://" }, allow_blank: true
  validates :lead_time_days, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

  scope :ordered, -> { order(:name) }

  # When an order placed on `day` should arrive: after the vendor's lead time, if it has one (ADR-074).
  def expected_on(day) = lead_time_days && day + lead_time_days
end
