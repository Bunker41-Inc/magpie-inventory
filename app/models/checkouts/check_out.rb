module Checkouts
  # Checks equipment or stock out to a person or job: one ledger transaction
  # (reason "checkout") and a checkout record, atomically and idempotently.
  # A lot-tracked item goes out from one lot, which it comes back to.
  class CheckOut
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :quantity, :string, default: "1"
    attribute :due_at, :datetime
    attribute :condition_out, :string
    attribute :notes, :string

    attr_accessor :organization, :actor, :item, :location, :item_unit, :lot, :person, :job, :idempotency_key
    attr_reader :checkout

    validates :item, :location, presence: true
    validate { errors.add(:base, "Choose who or which job it's going to") unless person || job }
    validate { errors.add(:quantity, "must be more than zero") unless item&.serialized? || Quantity.parse(quantity)&.positive? }
    validate { errors.add(:base, "Choose a serial number") if item&.serialized? && item_unit.nil? }
    validate { errors.add(:base, "Choose a lot") if item&.track_lots? && lot.nil? }

    def save
      return false unless valid?
      qty = item.serialized? ? BigDecimal(1) : Quantity.parse(quantity)
      ActiveRecord::Base.transaction do
        result = Inventory::Ledger.post!(
          organization:, actor:, kind: "checkout", idempotency_key:, job:,
          lines: [ Inventory::Ledger::Line.new(item:, location:, quantity: -qty, reason: "checkout", item_unit:, lot: (lot if item.track_lots?)) ],
          note: [ "To #{person&.name || job&.name}", notes.presence ].compact.join(" — ")
        )
        @checkout = Checkout.find_by(organization:, checkout_transaction: result.stock_transaction) if result.replayed?
        @checkout ||= organization.checkouts.create!(
          item:, item_unit:, lot: (lot if item.track_lots?), location:, person:, job:, quantity: qty, due_at:, condition_out:, notes:,
          checked_out_at: Time.current, checked_out_by: actor.user, checkout_transaction: result.stock_transaction
        )
      end
      true
    rescue Inventory::Ledger::Error, Authorization::NotAuthorized => e
      errors.add(:base, e.message)
      false
    end
  end
end
