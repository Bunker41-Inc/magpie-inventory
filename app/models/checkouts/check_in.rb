module Checkouts
  # Returns all or part of a checkout to a location (or records it lost).
  # Returned stock goes back through the ledger (reason "return"); lost
  # items stay out of stock and the checkout records the loss.
  class CheckIn
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :quantity, :string
    attribute :outcome, :string, default: "returned"
    attribute :condition, :string
    attribute :notes, :string

    attr_accessor :checkout, :actor, :location, :idempotency_key

    validates :outcome, inclusion: { in: %w[returned lost] }
    validate :quantity_valid

    def save
      return false unless valid?
      qty = parsed_quantity
      ActiveRecord::Base.transaction do
        checkout.lock!
        raise Inventory::Ledger::InvalidLine, "This checkout is already closed" unless checkout.open?
        raise Inventory::Ledger::InvalidLine, "Only #{Quantity.format(checkout.outstanding, checkout.item)} still out" if qty > checkout.outstanding
        txn = nil
        if outcome == "returned"
          txn = Inventory::Ledger.post!(
            organization: checkout.organization, actor:, kind: "return", idempotency_key:,
            lines: [ Inventory::Ledger::Line.new(item: checkout.item, location: return_location, quantity: qty, reason: "return", item_unit: checkout.item_unit, lot: checkout.lot) ],
            note: [ "From #{checkout.holder_name}", condition.presence && "Condition: #{condition}", notes.presence ].compact.join(" — ")
          ).stock_transaction
        elsif checkout.item_unit
          checkout.item_unit.update_columns(status: "lost", updated_at: Time.current)
        end
        checkout.returns.create!(organization: checkout.organization, location: return_location, quantity: qty, outcome:, condition:, notes:,
                                 returned_by: actor.user, stock_transaction: txn, created_at: Time.current)
        attrs = outcome == "returned" ? { returned_quantity: checkout.returned_quantity + qty } : { lost_quantity: checkout.lost_quantity + qty }
        checkout.assign_attributes(attrs)
        done = checkout.outstanding.zero?
        checkout.update!(status: done ? (checkout.returned_quantity.zero? ? "lost" : "returned") : "partially_returned", returned_at: (Time.current if done))
      end
      # Lost isn't coming back, so it's usage (Inventory::Forecast, ADR-078); nothing goes through the ledger to say so.
      UsageRatesJob.perform_later(checkout.organization_id, [ checkout.item_id ]) if outcome == "lost"
      true
    rescue Inventory::Ledger::Error, Authorization::NotAuthorized => e
      errors.add(:base, e.message)
      false
    end

    def return_location = location || checkout.location

    private

    def parsed_quantity = checkout.item.serialized? ? BigDecimal(1) : (Quantity.parse(quantity.presence || checkout.outstanding.to_s) || 0)

    def quantity_valid
      errors.add(:quantity, "must be more than zero") unless parsed_quantity.positive?
      raise Authorization::NotAuthorized unless actor&.can?("checkouts.manage", location: return_location)
    end
  end
end
