module Inventory
  # Reverses a posted transaction exactly once by posting the negated
  # movements as a new "reversal" transaction. The original is never modified.
  class Reversal
    def self.call(**) = new(**).call

    # `permission:` is Undo's (ADR-076): the permission the change itself needed, checked at every place it touched.
    def initialize(transaction:, actor:, note:, permission: nil)
      @transaction, @actor, @note, @permission = transaction, actor, note.to_s.strip, permission
    end

    def call
      raise Ledger::InvalidLine, "A reason is required to reverse a change" if @note.blank?
      raise Ledger::InvalidLine, "Reversals can't be reversed" if @transaction.kind == "reversal"
      raise Ledger::InvalidLine, "This change was already reversed" if @transaction.reversed?

      lines = @transaction.stock_movements.includes(:item, :location, :lot, :item_unit).reverse.map do |m|
        Ledger::Line.new(item: m.item, location: m.location, lot: m.lot, item_unit: m.item_unit,
                         quantity: -m.quantity_delta, reason: "reversal", unit_cost: m.unit_cost)
      end
      Ledger.post!(organization: @transaction.organization, actor: @actor, kind: "reversal",
                   idempotency_key: "reversal:#{@transaction.id}", lines:, note: @note, reversal_of: @transaction,
                   permission: @permission)
    end
  end
end
