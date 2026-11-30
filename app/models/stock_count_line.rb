class StockCountLine < ApplicationRecord
  include TenantScoped

  STATUSES = %w[pending counted recount].freeze

  belongs_to :stock_count
  belongs_to :item
  belongs_to :location
  belongs_to :lot, optional: true
  belongs_to :last_counted_by, class_name: "User", optional: true
  belongs_to :resolved_by, class_name: "User", optional: true
  has_many :entries, class_name: "StockCountEntry", foreign_key: :stock_count_line_id

  validates :status, inclusion: { in: STATUSES }
  validates :resolution, inclusion: { in: %w[adjust keep] }, allow_nil: true
  validates_same_organization :stock_count, :item, :location

  scope :counted, -> { where(status: "counted") }
  scope :uncounted, -> { where(status: %w[pending recount]) }
  scope :ordered, -> { joins(:location, :item).order("locations.name", "items.name") }

  def counted? = status == "counted"
  def pending? = status == "pending"
  def recount? = status == "recount"

  def current_entries = entries.where(round:).order(:recorded_at, :id)

  # Recomputes counted_quantity from this round's entries: "set" replaces the
  # running total, "add" increments it, and serial-number scans count each
  # unit once no matter how often it is scanned.
  def recompute!
    rows = current_entries.pluck(:mode, :quantity, :item_unit_id, :recorded_at, :user_id)
    if rows.empty?
      update!(counted_quantity: nil, status: round > 1 ? "recount" : "pending", counted_at: nil, first_counted_at: nil)
      return
    end
    total = BigDecimal(0)
    seen_units = Set.new
    rows.each do |mode, quantity, unit_id, _, _|
      if mode == "set"
        total = quantity
        seen_units.clear
      elsif unit_id
        next if seen_units.include?(unit_id)
        seen_units << unit_id
        total += 1
      else
        total += quantity
      end
    end
    total = BigDecimal(0) if total.negative?
    update!(counted_quantity: total, status: "counted", first_counted_at: rows.first[3], counted_at: rows.last[3], last_counted_by_id: rows.last[4])
  end
end
