# Append-only signed quantity change for one (item, location, lot, unit).
class StockMovement < ApplicationRecord
  include TenantScoped

  REASON_LABELS = {
    "initial" => "Starting stock", "receipt" => "Received", "usage" => "Used or sold",
    "transfer_out" => "Moved out", "transfer_in" => "Moved in", "checkout" => "Checked out",
    "return" => "Returned", "damage" => "Damaged", "loss" => "Lost", "correction" => "Correction",
    "count_adjustment" => "Count adjustment", "pick" => "Picked", "reversal" => "Reversal",
    "import" => "Imported", "found" => "Found",
    "expired" => "Expired", "spoiled" => "Went bad", "spilled" => "Spilled or dropped", "made_wrong" => "Made wrong"
  }.freeze

  # Reasons only past movements have: stock picked on a pick list, before pick
  # lists were removed (ADR-071). Their labels stay so history reads; the
  # ledger takes no new ones.
  HISTORY_REASONS = %w[pick].freeze

  # Reasons a person can pick when adding or removing stock by hand.
  ADD_REASONS = %w[receipt found return correction initial].freeze
  REMOVE_REASONS = %w[usage damage loss correction].freeze
  # Thrown out, logged on the waste screen (ADR-033). Also valid removals
  # anywhere else; the waste report adds them up.
  WASTE_REASONS = %w[expired spoiled spilled made_wrong].freeze
  # Everything that leaves stock without being used, sold or moved: the waste
  # report adds these up (ADR-034).
  WRITE_OFF_REASONS = (WASTE_REASONS + %w[damage loss]).freeze

  belongs_to :stock_transaction
  belongs_to :item
  belongs_to :location
  belongs_to :lot, optional: true
  belongs_to :item_unit, optional: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def readonly? = persisted?

  def reason_label = REASON_LABELS.fetch(reason, reason.humanize)
  def increase? = quantity_delta.positive?
  def quantity_before = quantity_after - quantity_delta
end
