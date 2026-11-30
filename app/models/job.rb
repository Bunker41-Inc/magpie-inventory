# A job, project or work order that inventory is reserved for, sent to,
# used on and returned from. Not a project-management tool: it exists for
# inventory accountability and job cost.
class Job < ApplicationRecord
  include TenantScoped

  STATUSES = { "planned" => "Planned", "active" => "Active", "completed" => "Completed", "cancelled" => "Cancelled" }.freeze

  belongs_to :location, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :checkouts, dependent: :restrict_with_error
  has_many :reservations, dependent: :destroy
  has_many :stock_transactions, dependent: :restrict_with_error
  has_many :pick_lists, dependent: :nullify

  validates :name, presence: true, length: { maximum: 120 }
  validates :vehicle, length: { maximum: 120 }
  validates :vin, length: { maximum: 17 }, format: { with: /\A[A-HJ-NPR-Z0-9]*\z/, message: "has letters a VIN never uses (no I, O or Q)" }
  before_validation { self.vin = vin.to_s.upcase.delete("^A-Z0-9").presence }
  validates :status, inclusion: { in: STATUSES.keys }
  validates_same_organization :location
  validate { errors.add(:ends_on, "must be after the start") if starts_on && ends_on && ends_on < starts_on }

  before_validation { self.number ||= organization&.next_number("job") }

  scope :open, -> { where(status: %w[planned active]) }
  scope :recent, -> { order(created_at: :desc) }

  def reference = "J-#{number.to_s.rjust(5, '0')}"
  def status_label = STATUSES[status]
  def open? = status.in?(%w[planned active])

  def movements = StockMovement.joins(:stock_transaction).where(stock_transactions: { organization_id:, job_id: id })

  # Stock used up on this job, with what it cost (ADR-030): parts used on it
  # and pick lists that took stock out for it, less unused parts handed back
  # to stores. Tools checked out to the job are lent, not used: their check-out
  # and return leave the cost alone (open ones show as tools out). Reversed
  # changes don't count. Cost is what each unit cost when it was used.
  def consumption
    used = movements.where(reason: %w[usage pick]).or(movements.where(reason: "return", stock_transactions: { kind: "adjustment" }))
                    .where.not(stock_transaction_id: StockTransaction.where(organization_id:).where.not(reversal_of_id: nil).select(:reversal_of_id))
                    .joins(:item)
    rows = used.group(:item_id).pluck(:item_id, Arel.sql("SUM(stock_movements.quantity_delta)"),
                                      Arel.sql("SUM(stock_movements.quantity_delta * COALESCE(stock_movements.unit_cost, items.cost))"))
    items = organization.items.where(id: rows.map(&:first)).index_by(&:id)
    rows.filter_map do |item_id, delta, value|
      next if delta.zero?
      { item: items[item_id], quantity: -delta, cost: value && -value }
    end
  end

  def total_cost = consumption.sum { |r| r[:cost] || 0 }
end
