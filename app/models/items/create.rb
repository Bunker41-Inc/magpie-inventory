module Items
  # Creates an item and (optionally) its starting stock in one database
  # transaction: if the stock can't be recorded, the item isn't created.
  # Starting stock follows the approval rules: when this person's changes need
  # approval, the item is created and its starting stock waits as a request.
  class Create
    Result = Data.define(:item, :success, :adjustment_request) do
      def success? = success
    end

    def self.call(**) = new(**).call

    # pack: { name: "Case", quantity: "12" } adds how it comes packed (ADR-026); with
    # quantity_in_packs the starting quantity is in those packs (4 cases of 12 = 48).
    def initialize(organization:, actor:, attributes:, initial_quantity: nil, location: nil, barcode: nil, idempotency_key:, pack: nil, quantity_in_packs: false)
      @organization, @actor, @attributes = organization, actor, attributes
      @initial_quantity = initial_quantity.presence
      @location, @barcode, @idempotency_key = location, barcode.presence, idempotency_key
      @pack = pack if pack && (pack[:name].present? || pack[:quantity].present?)
      @quantity_in_packs = quantity_in_packs
    end

    def call
      item = @organization.items.build(created_by: @actor.user)
      item.assign_attributes(@attributes)
      quantity = @initial_quantity && Quantity.parse(@initial_quantity)
      pack_size = validate_pack(item)
      quantity *= pack_size if quantity && pack_size && @quantity_in_packs

      validate_initial_stock(item, quantity)
      return Result.new(item:, success: false, adjustment_request: nil) if item.errors.any?

      ActiveRecord::Base.transaction do
        item.item_barcodes.build(organization: @organization, value: @barcode) if @barcode
        raise ActiveRecord::Rollback unless item.save
        if pack_size
          pack = item.item_packs.build(organization: @organization, name: @pack[:name].to_s.strip, quantity: pack_size)
          unless pack.save
            pack.errors.full_messages.each { |message| item.errors.add(:base, "Pack: #{message}") }
            raise ActiveRecord::Rollback
          end
        end
        @request = record_starting_stock(item, quantity) if quantity&.positive? && !item.serialized?
        AuditEvent.record("item.created", organization: @organization, user: @actor.user, auditable: item, data: { name: item.name })
      end
      Result.new(item:, success: item.persisted?, adjustment_request: @request)
    rescue Inventory::Ledger::Error, Authorization::NotAuthorized => e
      item.errors.add(:base, e.message)
      item.id = nil
      item.instance_variable_set(:@new_record, true)
      Result.new(item:, success: false, adjustment_request: nil)
    end

    private

    def validate_pack(item)
      return unless @pack
      size = Quantity.parse(@pack[:quantity].to_s)
      if @pack[:name].blank?
        item.errors.add(:base, "Give the pack a name, like Case or Box")
      elsif size.nil? || size <= 1
        item.errors.add(:base, "Say how many are in one #{@pack[:name].to_s.strip.downcase} (more than 1)")
      else
        return size
      end
      nil
    end

    def validate_initial_stock(item, quantity)
      return unless @initial_quantity
      if quantity.nil? || quantity.negative?
        item.errors.add(:base, "Starting quantity must be a number of 0 or more")
      elsif quantity.positive? && @location.nil?
        item.errors.add(:base, "Choose where this stock is")
      elsif quantity.positive? && !@actor.can?("stock.adjust", location: @location)
        item.errors.add(:base, "You don't have permission to add stock at #{@location.name}")
      end
    end

    # Posts the starting stock (or records it for approval). Lot-tracked items
    # get a default "Initial" lot, created when the stock is recorded.
    def record_starting_stock(item, quantity)
      adjustment = Inventory::Adjustment.new(change: "add", quantity: quantity.to_s("F"), reason: "initial", note: "Starting stock",
                                             lot_number: (item.track_lots? ? "Initial" : nil))
      adjustment.organization, adjustment.actor, adjustment.item, adjustment.location = @organization, @actor, item, @location
      adjustment.idempotency_key = @idempotency_key
      adjustment.request_source = "item_create"
      adjustment.save or raise Inventory::Ledger::InvalidLine, adjustment.errors.full_messages.to_sentence
      adjustment.request
    end
  end
end
