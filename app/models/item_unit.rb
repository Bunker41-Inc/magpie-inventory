# One physical unit of a serialized item. Its status/location are changed only
# by Inventory::Ledger as movements are posted.
class ItemUnit < ApplicationRecord
  include TenantScoped

  STATUSES = %w[in_stock checked_out retired lost].freeze
  CONDITIONS = %w[new good fair poor damaged].freeze

  belongs_to :item
  belongs_to :location, optional: true

  normalizes :serial_number, with: ->(s) { s.to_s.strip }

  validates :serial_number, presence: true, length: { maximum: 100 },
                            uniqueness: { scope: [ :organization_id, :item_id ], case_sensitive: false }
  validates :status, inclusion: { in: STATUSES }
  validates :condition, inclusion: { in: CONDITIONS }, allow_nil: true
  validates :maintenance_interval_days, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates_same_organization :item, :location
  validate { errors.add(:item, "isn't serialized") if item && !item.serialized? }

  scope :in_stock, -> { where(status: "in_stock") }
  scope :maintenance_due_by, ->(date) { where(maintenance_due_on: ..date) }

  # Maintenance done (a later date, or none), or the unit gone: its maintenance alert clears now (ADR-079).
  after_update_commit :settle_maintenance_alert, if: -> { saved_change_to_maintenance_due_on? || saved_change_to_status? }

  def in_stock? = status == "in_stock"
  def checked_out? = status == "checked_out"
  # "retired" is any unit that isn't here: removed (sold, used, thrown out) or
  # registered before it arrives. "Retired" read as taken out of service.
  STATUS_LABELS = { "in_stock" => "In stock", "checked_out" => "Checked out", "retired" => "Not in stock", "lost" => "Lost" }.freeze

  def status_label = STATUS_LABELS.fetch(status) { status.humanize }

  private

  def settle_maintenance_alert
    reason = Alerts::Evaluator.unit_reason(status, maintenance_due_on, organization.zone.today)
    return if reason == "rescheduled" && !saved_change_to_maintenance_due_on? # still due, on the same date
    Alerts::Evaluator.resolve_about!(self, "maintenance_due", reason)
  end
end
