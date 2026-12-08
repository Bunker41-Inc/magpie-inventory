# Stock workflow (documented in docs/DATA_MODEL.md):
#   draft      – editable, no stock effect
#   ready      – reservations created: stock is promised but still on hand
#   picking    – picked quantities recorded as people pick (no stock change yet)
#   completed  – ONE ledger transaction deducts (or moves) what was picked;
#                reservations released; shortages recorded
#   cancelled  – reservations released, no stock change
class PickList < ApplicationRecord
  include TenantScoped

  STATUSES = { "draft" => "Draft", "ready" => "Ready to pick", "picking" => "Picking", "completed" => "Completed", "cancelled" => "Cancelled" }.freeze
  OUTCOMES = { "deduct" => "Remove from stock (shipped or used)", "move" => "Move to another location" }.freeze

  belongs_to :destination_location, class_name: "Location", optional: true
  belongs_to :assigned_to, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :completion_transaction, class_name: "StockTransaction", optional: true
  has_many :lines, -> { order(:position, :id) }, class_name: "PickListLine", dependent: :destroy, inverse_of: :pick_list
  has_many :reservations, dependent: :destroy

  accepts_nested_attributes_for :lines, allow_destroy: true, reject_if: ->(a) { a["item_id"].blank? }

  validates :name, presence: true, length: { maximum: 120 }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :outcome, inclusion: { in: OUTCOMES.keys }
  validates :destination_location, presence: true, if: -> { outcome == "move" }
  # The work order or RO number it's for (ADR-064), recorded on the stock change when it's completed.
  normalizes :job_reference, with: ->(value) { value.squish.presence }
  validates :job_reference, length: { maximum: Inventory::Ledger::JOB_REFERENCE_LENGTH }
  validates_same_organization :destination_location

  before_validation { self.number ||= organization&.next_number("pick_list") }

  scope :open, -> { where(status: %w[draft ready picking]) }
  scope :overdue, ->(today = Date.current) { open.where(due_on: ...today) }
  scope :recent, -> { order(created_at: :desc) }

  def reference = "PL-#{number.to_s.rjust(5, '0')}"
  def status_label = STATUSES[status]
  STATUSES.each_key { |s| define_method(:"#{s}?") { status == s } }
  def open? = draft? || ready? || picking?
  def overdue?(today = Date.current) = open? && due_on.present? && due_on < today
  def progress_percent = lines.empty? ? 0 : (lines.sum(&:fraction_picked) * 100 / lines.size).round
end
