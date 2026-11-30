# Equipment or stock that left its location with a person or job and is
# expected back. Stock effects go through the ledger (checkout / return).
class Checkout < ApplicationRecord
  include TenantScoped

  STATUSES = { "out" => "Checked out", "partially_returned" => "Partly returned", "returned" => "Returned", "lost" => "Lost" }.freeze

  belongs_to :item
  belongs_to :item_unit, optional: true
  belongs_to :lot, optional: true
  belongs_to :location
  belongs_to :person, optional: true
  belongs_to :job, optional: true
  belongs_to :checked_out_by, class_name: "User", optional: true
  belongs_to :checkout_transaction, class_name: "StockTransaction", optional: true
  has_many :returns, class_name: "CheckoutReturn", dependent: :destroy

  validates_same_organization :item, :location, :person, :job, :lot

  scope :open, -> { where(status: %w[out partially_returned]) }
  scope :overdue, -> { open.where(due_at: ...Time.current) }
  scope :recent, -> { order(checked_out_at: :desc) }

  def open? = status.in?(%w[out partially_returned])
  def outstanding = quantity - returned_quantity - lost_quantity
  def overdue? = open? && due_at.present? && due_at.past?
  def status_label = overdue? ? "Overdue" : STATUSES[status]
  def holder_name = person&.name || job&.name
end
