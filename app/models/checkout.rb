# Equipment or stock that left its location with a person and is
# expected back. Stock effects go through the ledger (checkout / return).
class Checkout < ApplicationRecord
  include TenantScoped

  # "undone": taken back from the toast within 30 seconds (ADR-076); its stock came back through a reversal.
  STATUSES = { "out" => "Checked out", "partially_returned" => "Partly returned", "returned" => "Returned", "lost" => "Lost",
               "undone" => "Undone" }.freeze

  belongs_to :item
  belongs_to :item_unit, optional: true
  belongs_to :lot, optional: true
  belongs_to :location
  belongs_to :person
  belongs_to :checked_out_by, class_name: "User", optional: true
  belongs_to :checkout_transaction, class_name: "StockTransaction", optional: true
  has_many :returns, class_name: "CheckoutReturn", dependent: :destroy

  validates_same_organization :item, :location, :person, :lot

  scope :open, -> { where(status: %w[out partially_returned]) }
  scope :overdue, -> { open.where(due_at: ...Time.current) }
  scope :recent, -> { order(checked_out_at: :desc) }

  # Back, lost, undone or given more time: its overdue alert clears now, saying which (ADR-079).
  after_update_commit :settle_overdue_alert, if: -> { saved_change_to_status? || saved_change_to_due_at? }

  def open? = status.in?(%w[out partially_returned])
  def outstanding = quantity - returned_quantity - lost_quantity
  def overdue? = open? && due_at.present? && due_at.past?
  def status_label = overdue? ? "Overdue" : STATUSES[status]
  def holder_name = person&.name

  private

  def settle_overdue_alert
    reason = open? ? ("rescheduled" unless overdue?) : Alerts::Evaluator::CHECKOUT_REASONS.fetch(status, "cleared")
    Alerts::Evaluator.resolve!(organization, "checkout:#{id}:overdue", reason) if reason
  end
end
