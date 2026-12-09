module Inventory
  # "Update stock" — add, remove or set the quantity of one item at one
  # location. Validates input, then posts through the ledger — or, when the
  # organization requires approval for this person, records an
  # AdjustmentRequest instead (see Inventory::AdjustmentApproval).
  class Adjustment
    include ActiveModel::Model
    include ActiveModel::Attributes

    CHANGES = %w[add remove set].freeze

    attribute :change, :string, default: "add"
    attribute :quantity, :string
    attribute :reason, :string
    attribute :note, :string
    attribute :expected_quantity, :string
    attribute :lot_number, :string
    attribute :lot_expires_on, :date
    attribute :serial_numbers, :string
    # The work order or RO number it was used on (ADR-064).
    attribute :job_reference, :string
    # The web forms ask for a new lot's expiry when the item tracks expiry dates, as they ask for its lot number.
    attribute :require_expiry, :boolean, default: false

    attr_accessor :organization, :actor, :item, :location, :lot, :unit_ids, :idempotency_key
    # Where a request came from ("web", "api", "offline", "item_create").
    attr_accessor :request_source
    # Set by AdjustmentApproval when an approver applies a request.
    attr_accessor :approving
    # `result` after posting; `request` when the change is waiting for approval.
    attr_reader :result, :request, :request_replayed

    validates :change, inclusion: { in: CHANGES }
    validates :item, :location, presence: true
    validate :quantity_is_valid
    validate :reason_is_valid
    validate :note_required_for_set
    validate :expiry_required_for_new_lot
    validates :job_reference, length: { maximum: Ledger::JOB_REFERENCE_LENGTH }

    def self.reasons_for(change)
      case change
      when "add" then StockMovement::ADD_REASONS
      when "remove" then StockMovement::REMOVE_REASONS
      else %w[correction]
      end
    end

    def save
      return false unless valid?
      return submit_for_approval! if approval_required?
      if approving.nil? && (existing = organization.adjustment_requests.find_by(idempotency_key:))
        # Retry of a submission that went to approval (e.g. the setting changed meanwhile).
        @request, @request_replayed = existing, true
        return true
      end
      @result = Ledger.post!(organization:, actor:, kind: "adjustment", idempotency_key:, lines:, note: note, job_reference:,
                             source: approving, metadata: approval_metadata)
      true
    rescue Ledger::StaleQuantity => e
      errors.add(:base, e.message + ". Check the number and save again to apply it.")
      self.expected_quantity = e.current.to_s("F")
      false
    rescue Ledger::Error, AdjustmentApproval::Error, Authorization::NotAuthorized, ActiveRecord::RecordInvalid => e
      errors.add(:base, e.message)
      false
    end

    def pending_approval? = request.present?

    def approval_required?
      approving.nil? && AdjustmentApproval.required?(organization:, actor:, location:, quantity_change: requested_change, item:)
    end

    # Signed quantity change this adjustment asks for (set → difference from now).
    def requested_change
      if item.serialized?
        BigDecimal(change == "add" ? serial_list.size : -Array(unit_ids).compact_blank.size)
      elsif (q = parsed_quantity)
        case change
        when "add" then q
        when "remove" then -q
        else q - current_quantity
        end
      end
    end

    # Records an approval request instead of changing stock. Raises on invalid
    # input (callers that want errors on the form use #save). Checks what the
    # ledger would check now, so people hear about problems immediately rather
    # than when an approver tries to apply the change.
    def submit_for_approval!
      if (existing = StockTransaction.find_by(organization_id: organization.id, idempotency_key:))
        @result = Ledger::Result.new(stock_transaction: existing, replayed: true)
        return true
      end
      raise Authorization::NotAuthorized, "You don't have permission to change stock at #{location.name}" unless actor.can?("stock.adjust", location:)
      raise Ledger::InvalidLine, "#{item.name} is archived" if item.archived? && change != "set"

      # Like the ledger, refuse a "set" based on a number that has since moved on.
      if change == "set" && expected_quantity.present? && (expected = Quantity.parse(expected_quantity)) != current_quantity
        raise Ledger::StaleQuantity.new(item:, location:, expected:, current: current_quantity)
      end

      delta = requested_change
      attrs = { item:, location:, job_reference: job_reference.to_s.squish.presence, change:, reason: effective_reason, note: note.to_s.strip.presence&.first(2000),
                source: request_source || "web", quantity_before: current_quantity }
      if item.serialized?
        if change == "add"
          raise Ledger::InvalidLine, "Enter at least one serial number" if serial_list.empty?
          attrs.merge!(serial_numbers: serial_list, quantity: serial_list.size)
        else
          units = item.item_units.in_stock.where(id: Array(unit_ids), location:).to_a
          raise Ledger::InvalidLine, "Choose which serial numbers to remove" if units.empty?
          attrs.merge!(item_unit_ids: units.map(&:id), quantity: units.size)
          delta = BigDecimal(-units.size)
        end
      else
        attrs[:quantity] = parsed_quantity
      end
      attrs.merge!(lot_attributes_for_request) if item.track_lots?
      if delta.negative? && !item.serialized? && !organization.allow_negative_stock && attrs[:quantity_before] + delta < 0
        raise Ledger::InsufficientStock.new(item:, location:, available: attrs[:quantity_before], requested: -delta)
      end

      @request, @request_replayed = AdjustmentApproval.submit!(organization:, actor:, idempotency_key:,
                                                               attributes: attrs.merge(quantity_change: delta))
      true
    end

    def parsed_quantity = Quantity.parse(quantity)

    def current_quantity
      return 0 unless item && location
      StockLevel.where(organization_id: organization.id, item:, location:, lot: resolved_lot_for_lookup).sum(:quantity)
    end

    private

    def approval_metadata
      return {} unless approving
      Current.request_metadata.merge(adjustment_request_id: approving.id, requested_by_user_id: approving.requested_by_id)
    end

    # Existing lot, or a new lot number (created when the request is approved).
    def lot_attributes_for_request
      if (existing = resolved_lot_for_lookup)
        { lot: existing }
      elsif lot_number.blank?
        raise Ledger::InvalidLine, "Enter a lot number"
      elsif change == "add"
        { lot_number: lot_number.strip, lot_expires_on: }
      else
        raise Ledger::InvalidLine, "Lot #{lot_number} doesn't exist for #{item.name}"
      end
    end

    def lines
      if item.serialized?
        serial_lines
      else
        delta = case change
        when "add" then parsed_quantity
        when "remove" then -parsed_quantity
        else parsed_quantity
        end
        [ Ledger::Line.new(item:, location:, quantity: delta, reason: effective_reason, lot: resolved_lot!,
                           mode: (change == "set" ? :set : :delta),
                           expected_quantity: (change == "set" ? Quantity.parse(expected_quantity) : nil)) ]
      end
    end

    def serial_lines
      if change == "add"
        serial_list.map do |serial|
          unit = item.item_units.find_by("lower(serial_number) = ?", serial.downcase) ||
                 item.item_units.create!(organization:, serial_number: serial, status: "retired")
          Ledger::Line.new(item:, location:, quantity: 1, reason: effective_reason, item_unit: unit)
        end
      else
        units = item.item_units.where(id: Array(unit_ids)).to_a
        raise Ledger::InvalidLine, "Choose which serial numbers to remove" if units.empty?
        units.map { |unit| Ledger::Line.new(item:, location:, quantity: -1, reason: effective_reason, item_unit: unit) }
      end
    end

    def serial_list = serial_numbers.to_s.split(/[\n,]/).map(&:strip).compact_blank.uniq

    def effective_reason = change == "set" ? "correction" : reason

    def resolved_lot_for_lookup
      return nil unless item&.track_lots?
      lot || (lot_number.present? ? item.lots.find_by("lower(number) = ?", lot_number.strip.downcase) : nil)
    end

    def resolved_lot!
      return nil unless item.track_lots?
      return lot if lot
      raise Ledger::InvalidLine, "Enter a lot number" if lot_number.blank?
      existing = item.lots.find_by("lower(number) = ?", lot_number.strip.downcase)
      return existing if existing
      raise Ledger::InvalidLine, "Lot #{lot_number} doesn't exist for #{item.name}" unless change == "add"
      item.lots.create!(organization:, number: lot_number.strip, expires_on: lot_expires_on)
    end

    def quantity_is_valid
      return if item&.serialized?
      q = parsed_quantity
      if q.nil?
        errors.add(:quantity, "must be a number")
      elsif change == "set" ? q.negative? : !q.positive?
        errors.add(:quantity, change == "set" ? "can't be negative" : "must be more than zero")
      end
    end

    def reason_is_valid
      return if change == "set"
      valid = self.class.reasons_for(change).include?(reason) || (change == "remove" && StockMovement::WASTE_REASONS.include?(reason))
      errors.add(:reason, "is required") unless valid
    end

    def note_required_for_set
      errors.add(:note, "is required when correcting a quantity") if change == "set" && note.blank?
    end

    def expiry_required_for_new_lot
      return unless require_expiry && change == "add" && item&.track_expiry? && lot.nil? && lot_number.present? && lot_expires_on.nil?
      errors.add(:base, "Enter when lot #{lot_number.strip} expires") unless resolved_lot_for_lookup
    end
  end
end
