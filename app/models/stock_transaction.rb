# One business operation on stock (an adjustment, a transfer, a receipt…).
# Immutable once written (database trigger); corrections are new reversal
# transactions. Only Inventory::Ledger creates these.
class StockTransaction < ApplicationRecord
  include TenantScoped

  # "pick" is only in history: stock picked on pick lists, removed in ADR-071.
  KIND_LABELS = {
    "adjustment" => "Stock updated", "transfer" => "Moved", "receipt" => "Received",
    "count" => "Count adjustment", "checkout" => "Checked out", "return" => "Returned",
    "pick" => "Picked", "import" => "Imported", "reversal" => "Reversed"
  }.freeze

  belongs_to :user, optional: true
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :reversal_of, class_name: "StockTransaction", optional: true
  has_one :reversal, class_name: "StockTransaction", foreign_key: :reversal_of_id, inverse_of: :reversal_of
  has_many :stock_movements, -> { order(:id) }, inverse_of: :stock_transaction

  scope :recent, -> { order(occurred_at: :desc, id: :desc) }

  # The ledger is append-only, so transactions outlive the kinds of record that made them (pick lists went in
  # ADR-071): a source the app no longer has reads as none, instead of failing to load.
  def self.polymorphic_class_for(name)
    super
  rescue NameError
    nil
  end

  def readonly? = persisted?

  def kind_label = KIND_LABELS.fetch(kind, kind.humanize)
  def reversed? = reversal.present?
  def reversible? = kind != "reversal" && !reversed?
end
