module Sync
  # Applies a batch of mutations recorded on a device while offline.
  #
  # * Processed in the order the device recorded them.
  # * Each has a client operation id; a replay returns the stored outcome.
  # * Quantities are applied as deltas through the normal domain operations.
  #   "Set quantity" requires the quantity the device last saw: if the server
  #   moved on, the mutation is a visible conflict, never last-write-wins.
  # * Outcomes: applied, conflict (needs a person), rejected (invalid/forbidden).
  #   An adjustment that needs approval is "applied" (the server accepted it
  #   and will not change its answer) with data.approval_status = "pending";
  #   stock changes when an approver accepts it. Clients keep unknown statuses
  #   queued, so no new status is introduced.
  # * Sent by the native apps' queue (API token) and by the web app's offline
  #   queue (session, OfflineMutationsController; ADR-049). Lot-tracked stock
  #   names its lot (lot_id); use on a job names the job (job_id).
  class Mutations
    MAX_BATCH = 200
    TYPES = %w[count_entry.create adjustment.create transfer.create].freeze

    def self.call(**) = new(**).call

    def initialize(organization:, membership:, api_token:, mutations:, sent_at: nil)
      @org, @membership, @token = organization, membership, api_token
      @mutations = Array(mutations).first(MAX_BATCH)
      @sent_at = sent_at
    end

    def call
      @mutations.map { |m| process(m.respond_to?(:to_unsafe_h) ? m.to_unsafe_h : m.to_h) }
    end

    private

    def process(m)
      id = m["id"].to_s
      if id.blank? || id.length > 100
        return { "id" => id, "status" => "rejected", "code" => "invalid", "message" => "Each operation needs an id of at most 100 characters" }
      end
      if (existing = OfflineMutation.find_by(organization_id: @org.id, client_operation_id: id))
        return existing.result.merge("id" => id, "status" => existing.status, "replayed" => true)
      end
      type = m["type"].to_s
      payload = (m["payload"] || {}).to_h
      result = begin
        raise ArgumentError, "Unknown operation type #{type}" unless TYPES.include?(type)
        { "status" => "applied", "data" => apply(type, id, payload, m["recorded_at"]) }
      rescue Authorization::NotAuthorized => e
        { "status" => "rejected", "code" => "forbidden", "message" => e.message }
      rescue Inventory::Ledger::StaleQuantity => e
        { "status" => "conflict", "code" => "stale_quantity", "message" => e.message, "current_quantity" => Quantity.to_api(e.current) }
      rescue Inventory::Ledger::InsufficientStock => e
        { "status" => "conflict", "code" => "insufficient_stock", "message" => e.message, "available" => Quantity.to_api(e.available) }
      rescue Counts::Conflict => e
        { "status" => "conflict", "code" => "count_closed", "message" => e.message }
      rescue ActiveRecord::RecordNotFound
        { "status" => "rejected", "code" => "not_found", "message" => "The item, location or count no longer exists or isn't available to you" }
      rescue Inventory::Ledger::Error, Counts::Error, ArgumentError, ActiveRecord::RecordInvalid => e
        { "status" => "rejected", "code" => "invalid", "message" => e.message }
      end
      store(id, type, payload, m["recorded_at"], result)
      result.merge("id" => id)
    end

    def apply(type, id, p, recorded_at)
      case type
      when "count_entry.create"
        count = @org.stock_counts.find(p.fetch("count_id"))
        r = Counts::RecordEntry.call(
          count:, actor: @membership, client_uuid: id, quantity: p["quantity"] || 1, mode: p["mode"] || "add",
          line: (count.lines.find(p["line_id"]) if p["line_id"].present?),
          item: (@org.items.find(p["item_id"]) if p["item_id"].present?),
          location: (@membership.visible_locations.find(p["location_id"]) if p["location_id"].present?),
          code: p["code"], source: "offline", recorded_at:, sent_at: @sent_at, device_id: @token&.device_id,
          packs: (p["packs"] if p["packs"].is_a?(Hash)), lot_number: p["lot_number"], lot_expires_on: p["lot_expires_on"]
        )
        { "entry_status" => r.status.to_s, "line_id" => r.line&.id, "counted_quantity" => Quantity.to_api(r.line&.reload&.counted_quantity), "message" => r.message }
      when "adjustment.create"
        item = @org.items.find(p.fetch("item_id"))
        op = Inventory::Adjustment.new(p.slice("change", "quantity", "reason", "note", "expected_quantity", "lot_number", "lot_expires_on"))
        op.organization, op.actor, op.item = @org, @membership, item
        op.location = @membership.visible_locations.find(p.fetch("location_id"))
        op.lot = item.lots.find(p["lot_id"]) if p["lot_id"].present?
        op.job = @org.jobs.open.find(p["job_id"]) if p["job_id"].present? && @org.feature?("jobs")
        op.idempotency_key = "sync:u#{@membership.user_id}:#{id}"
        op.request_source = "offline"
        if op.change == "set" && op.expected_quantity.blank?
          raise ArgumentError, "Offline 'set quantity' must include the quantity the device last saw"
        end
        op.valid? or raise ArgumentError, op.errors.full_messages.to_sentence
        return save!(op) unless op.approval_required?
        op.submit_for_approval!
        if op.request
          { "transaction_id" => nil, "changed" => false, "approval_status" => "pending",
            "adjustment_request_id" => op.request.id, "reference" => op.request.reference }
        else # this key was already used by a posted transaction
          { "transaction_id" => op.result.stock_transaction&.id, "changed" => false }
        end
      when "transfer.create"
        item = @org.items.find(p.fetch("item_id"))
        op = Inventory::Transfer.new(p.slice("quantity", "note"))
        op.organization, op.actor, op.item = @org, @membership, item
        op.from_location = @membership.visible_locations.find(p.fetch("from_location_id"))
        op.to_location = @membership.visible_locations.find(p.fetch("to_location_id"))
        op.lot = item.lots.find(p["lot_id"]) if p["lot_id"].present?
        op.idempotency_key = "sync:u#{@membership.user_id}:#{id}"
        save!(op)
      end
    end

    # Form objects collect ledger errors; re-raise conflicts so they're classified.
    def save!(op)
      op.valid? or raise ArgumentError, op.errors.full_messages.to_sentence
      op.instance_variable_set(:@result, Inventory::Ledger.post!(
        organization: op.organization, actor: op.actor, kind: op.is_a?(Inventory::Transfer) ? "transfer" : "adjustment",
        idempotency_key: op.idempotency_key, lines: op.send(:lines), note: op.note, job: (op.job if op.respond_to?(:job))
      ))
      txn = op.result.stock_transaction
      { "transaction_id" => txn&.id, "changed" => !op.result.noop? }
    end

    def store(id, type, payload, recorded_at, result)
      OfflineMutation.create!(organization: @org, user: @membership.user, api_token: @token, client_operation_id: id,
                              operation_type: type.presence || "unknown", payload:, status: result["status"], result:,
                              client_recorded_at: (Time.zone.parse(recorded_at.to_s) rescue nil))
    rescue ActiveRecord::RecordNotUnique
      nil # a concurrent replay stored it first; the operation itself was idempotent
    end
  end
end
