# Recurring count definition. A daily job creates a draft (or started) count
# from each due template. Cycle templates pick the items counted least recently.
class CountTemplate < ApplicationRecord
  include TenantScoped

  FREQUENCIES = { "daily" => "day", "weekly" => "week", "monthly" => "month" }.freeze

  belongs_to :created_by, class_name: "User", optional: true
  has_many :stock_counts, dependent: :nullify

  validates :name, presence: true
  validates :frequency, inclusion: { in: FREQUENCIES.keys }
  validates :interval, numericality: { only_integer: true, in: 1..52 }
  validates :cycle_size, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :next_run_on, presence: true

  scope :due, ->(date = Date.current) { where(active: true).where(next_run_on: ..date) }

  def cycle? = cycle_size.present?
  # Chosen items (Count them every week, from items often off: ADR-079).
  def scope_item_ids = Array(scope["item_ids"]).map(&:to_i)

  def schedule_label = "Every #{interval == 1 ? '' : "#{interval} "}#{FREQUENCIES[frequency].pluralize(interval)}"

  def advance!
    step = { "daily" => interval.days, "weekly" => interval.weeks, "monthly" => interval.months }.fetch(frequency)
    next_date = next_run_on
    next_date += step while next_date <= Date.current
    update!(next_run_on: next_date, last_run_at: Time.current)
  end
end
