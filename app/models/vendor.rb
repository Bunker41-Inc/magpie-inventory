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

  # How long its orders usually take, worked out from them (Purchasing::LeadTimes, ADR-078); nil with too few orders.
  def learned_lead_time
    @learned_lead_time = Purchasing::LeadTimes.new(organization).for(self) unless defined?(@learned_lead_time)
    @learned_lead_time
  end

  # The lead time someone typed, else the learned one: what expected dates use. What was typed is never changed by
  # what's learned (ADR-078).
  def planning_lead_time_days = lead_time_days || learned_lead_time&.days

  # When an order placed on `day` should arrive: after the vendor's lead time, if it has one (ADR-074), or how long its
  # orders usually take when none is typed (ADR-078).
  def expected_on(day) = (days = planning_lead_time_days) && day + days

  def reload(*)
    remove_instance_variable(:@learned_lead_time) if defined?(@learned_lead_time)
    super
  end
end
