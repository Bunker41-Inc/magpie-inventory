module Inventory
  # "Move stock" — moves a quantity (or serial units) of one item between two
  # locations as a single ledger transaction (transfer_out + transfer_in).
  class Transfer
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :quantity, :string
    attribute :note, :string

    attr_accessor :organization, :actor, :item, :from_location, :to_location, :lot, :unit_ids, :idempotency_key
    attr_reader :result

    validates :item, :from_location, :to_location, presence: true
    validate :locations_differ
    validate :quantity_is_valid

    def save
      return false unless valid?
      @result = Ledger.post!(organization:, actor:, kind: "transfer", idempotency_key:, lines:, note:)
      true
    rescue Ledger::Error, Authorization::NotAuthorized => e
      errors.add(:base, e.message)
      false
    end

    def available
      return 0 unless item && from_location
      StockLevel.where(organization_id: organization.id, item:, location: from_location, lot:).sum(:quantity)
    end

    private

    def lines
      if item.serialized?
        units = item.item_units.where(id: Array(unit_ids)).to_a
        raise Ledger::InvalidLine, "Choose which serial numbers to move" if units.empty?
        units.flat_map do |unit|
          [ Ledger::Line.new(item:, location: from_location, quantity: -1, reason: "transfer_out", item_unit: unit),
            Ledger::Line.new(item:, location: to_location, quantity: 1, reason: "transfer_in", item_unit: unit) ]
        end
      else
        q = Quantity.parse(quantity)
        [ Ledger::Line.new(item:, location: from_location, quantity: -q, reason: "transfer_out", lot:),
          Ledger::Line.new(item:, location: to_location, quantity: q, reason: "transfer_in", lot:) ]
      end
    end

    def locations_differ
      errors.add(:to_location, "must be different from where it's coming from") if from_location && from_location == to_location
    end

    def quantity_is_valid
      return if item&.serialized?
      q = Quantity.parse(quantity)
      errors.add(:quantity, "must be more than zero") unless q&.positive?
    end
  end
end
