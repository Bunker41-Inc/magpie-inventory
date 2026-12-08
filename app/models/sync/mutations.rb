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
  # * Items can be added and edited offline (ADR-050). An item added offline is
  #   named "new:<the id of the operation that adds it>" by what follows it, so
  #   it can be moved, counted or edited before it reaches the server. An edit
  #   carries the values the device saw: a field someone else changed
  #   meanwhile is left as they made it, and reported back as a clash.
  # * A delivery can be checked in offline against its purchase order, a pick
  #   list picked and completed, and things lent out and back (ADR-051-053).
  # * A count can be finished offline (count.submit, ADR-057), sent after its entries.
  class Mutations
    MAX_BATCH = 200
    TYPES = %w[count_entry.create count.submit adjustment.create transfer.create item.create item.update purchase_order.receive
               pick.record pick_list.complete checkout.create checkout.return].freeze
    # What an offline edit can change (ADR-050). Each field is applied unless someone else changed it meanwhile.
    EDITABLE = { "name" => "Name", "sku" => "SKU", "description" => "Description", "category_id" => "Category",
                 "min_quantity" => "Minimum", "reorder_quantity" => "Reorder quantity" }.freeze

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
      rescue Purchasing::Error => e # over-receiving, an order closed meanwhile: a person decides
        { "status" => "conflict", "code" => "purchasing", "message" => e.message }
      rescue Picking::Error => e # over-picking, a list completed or cancelled meanwhile
        { "status" => "conflict", "code" => "picking", "message" => e.message }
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
          item: (find_item(p["item_id"]) if p["item_id"].present?),
          location: (@membership.visible_locations.find(p["location_id"]) if p["location_id"].present?),
          code: p["code"], source: "offline", recorded_at:, sent_at: @sent_at, device_id: @token&.device_id,
          packs: (p["packs"] if p["packs"].is_a?(Hash)), lot_number: p["lot_number"], lot_expires_on: p["lot_expires_on"]
        )
        { "entry_status" => r.status.to_s, "line_id" => r.line&.id, "counted_quantity" => Quantity.to_api(r.line&.reload&.counted_quantity), "message" => r.message }
      when "count.submit"
        count = @org.stock_counts.find(p.fetch("count_id"))
        Counts::Workflow.submit!(count:, actor: @membership)
        { "count_id" => count.id, "count_status" => count.reload.status }
      when "adjustment.create"
        item = find_item(p.fetch("item_id"))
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
        item = find_item(p.fetch("item_id"))
        op = Inventory::Transfer.new(p.slice("quantity", "note"))
        op.organization, op.actor, op.item = @org, @membership, item
        op.from_location = @membership.visible_locations.find(p.fetch("from_location_id"))
        op.to_location = @membership.visible_locations.find(p.fetch("to_location_id"))
        op.lot = item.lots.find(p["lot_id"]) if p["lot_id"].present?
        op.idempotency_key = "sync:u#{@membership.user_id}:#{id}"
        save!(op)
      when "item.create" then create_item(id, p)
      when "item.update" then update_item(p)
      when "purchase_order.receive" then receive_order(id, p)
      when "pick.record" then record_pick(p)
      when "pick_list.complete" then complete_pick_list(p)
      when "checkout.create" then check_out(id, p)
      when "checkout.return" then check_in(id, p)
      end
    end

    # Lending something out offline (ADR-053), as the check-out screen does: to a contact, a team member ("user:5",
    # who gets a contact on first use), someone new by name, or a job. Serial-numbered items are lent online.
    def check_out(id, p)
      raise Authorization::NotAuthorized, "Check-outs are turned off" unless @org.feature?("checkouts")
      raise Authorization::NotAuthorized, "You can't check things out" unless @membership.can?("checkouts.manage")
      item = find_item(p.fetch("item_id"))
      form = Checkouts::CheckOut.new(p.slice("quantity", "due_at", "condition_out", "notes"))
      form.organization, form.actor, form.item = @org, @membership, item
      form.location = @membership.visible_locations.find(p.fetch("location_id"))
      form.lot = item.lots.find(p["lot_id"]) if p["lot_id"].present?
      form.job = @org.jobs.open.find(p["job_id"]) if p["job_id"].present? && @org.feature?("jobs")
      form.idempotency_key = "sync:u#{@membership.user_id}:#{id}"
      ActiveRecord::Base.transaction do # someone new isn't kept if lending fails
        form.person = holder(p)
        form.save or raise ArgumentError, form.errors.full_messages.to_sentence
      end
      { "checkout_id" => form.checkout.id }
    end

    def holder(p)
      kind, ref = p["holder"].to_s.split(":", 2)
      case kind
      when "person" then @org.people.active.find(ref)
      when "user" then Person.for_user(@org, @org.users.find(ref))
      when "new" then (name = p["new_person_name"].to_s.strip.presence) && @org.people.create!(name:)
      end
    end

    def check_in(id, p)
      raise Authorization::NotAuthorized, "Check-outs are turned off" unless @org.feature?("checkouts")
      checkout = @org.checkouts.find(p.fetch("checkout_id"))
      form = Checkouts::CheckIn.new(p.slice("quantity", "outcome", "condition", "notes"))
      form.checkout, form.actor = checkout, @membership
      form.location = @membership.visible_locations.find_by(id: p["location_id"])
      form.idempotency_key = "sync:u#{@membership.user_id}:#{id}"
      form.save or raise ArgumentError, form.errors.full_messages.to_sentence
      { "checkout_id" => checkout.id, "status" => checkout.reload.status }
    end

    # A pick made offline (ADR-051), as the picking screen records it: a quantity (set or added), or a lot chosen.
    # Serial numbers are picked online, from the server's list.
    def record_pick(p)
      raise Authorization::NotAuthorized, "Pick lists are turned off" unless @org.feature?("pick_lists")
      list = @org.pick_lists.find(p.fetch("pick_list_id"))
      line = list.lines.find(p.fetch("line_id"))
      if p["lot_id"].present?
        Picking::Workflow.choose_lot!(list:, actor: @membership, line:, lot: Lot.where(organization_id: @org.id).find(p["lot_id"]))
      else
        Picking::Workflow.pick!(list:, actor: @membership, line:, quantity: p["quantity"].presence || 1, mode: p["mode"].presence_in(%w[add set]) || "add")
      end
      { "line_id" => line.id, "picked" => Quantity.to_api(line.reload.quantity_picked), "progress" => list.reload.progress_percent }
    end

    def complete_pick_list(p)
      raise Authorization::NotAuthorized, "Pick lists are turned off" unless @org.feature?("pick_lists")
      list = @org.pick_lists.find(p.fetch("pick_list_id"))
      Picking::Workflow.complete!(list:, actor: @membership, shortage_reason: p["shortage_reason"].presence)
      { "pick_list_id" => list.id, "status" => list.reload.status }
    end

    # A delivery checked in offline (ADR-051): the same as the receiving screen (Purchasing::Receive), with what was
    # entered there.
    def receive_order(id, p)
      raise Authorization::NotAuthorized, "Purchasing is turned off" unless @org.feature?("purchasing")
      po = @org.purchase_orders.find(p.fetch("purchase_order_id"))
      result = Purchasing::Receive.call(po:, actor: @membership, location: @membership.visible_locations.find(p.fetch("location_id")),
                                        quantities: (p["quantities"] || {}).to_h, lots: (p["lots"] || {}).to_h, lot_expiries: (p["lot_expiries"] || {}).to_h,
                                        serials: (p["serials"] || {}).to_h, notes: p["notes"], idempotency_key: "sync:u#{@membership.user_id}:#{id}")
      closed = p["close_short"].to_s == "1" && @membership.can?("purchasing.manage") && po.reload.partially_received? && Purchasing::Workflow.close!(po:, actor: @membership)
      { "receipt_id" => result.receipt.id, "replayed" => result.replayed, "closed" => !!closed }
    end

    # An item by id, or one added offline by the operation that added it ("new:<operation id>").
    def find_item(ref)
      ref = ref.to_s
      return @org.items.find(ref) unless ref.start_with?("new:")
      added = OfflineMutation.find_by(organization_id: @org.id, client_operation_id: ref.delete_prefix("new:"), operation_type: "item.create", status: "applied")
      raise ActiveRecord::RecordNotFound unless added
      @org.items.find(added.result.dig("data", "item_id"))
    end

    # The same as adding an item online (Items::Create): starting stock follows the approval rules.
    def create_item(id, p)
      raise Authorization::NotAuthorized, "You can't add items" unless @membership.can?("items.manage")
      attributes = p.slice("name", "sku", "description", "item_type", "unit_id", "min_quantity", "reorder_quantity")
      attributes["category_id"] = @org.categories.find(p["category_id"]).id if p["category_id"].present?
      barcodes = Array(p["barcodes"]).map(&:to_s).map(&:strip).compact_blank.uniq
      result = Items::Create.call(organization: @org, actor: @membership, attributes:, barcode: barcodes.first,
                                  initial_quantity: p["initial_quantity"], idempotency_key: "sync:u#{@membership.user_id}:#{id}",
                                  location: (@membership.visible_locations.find(p["location_id"]) if p["location_id"].present?))
      raise ArgumentError, result.item.errors.full_messages.to_sentence unless result.success?
      item = result.item
      barcodes.drop(1).each { |value| item.item_barcodes.create!(organization: @org, value:) }
      { "item_id" => item.id, "code" => item.code, "approval_status" => ("pending" if result.adjustment_request) }.compact
    end

    # Each field the device changed, unless someone else changed it since the device saw it (`base`): then it stays as
    # they made it, and the result says so. Barcodes are added and removed one by one.
    def update_item(p)
      raise Authorization::NotAuthorized, "You can't edit items" unless @membership.can?("items.manage")
      item = find_item(p.fetch("item_id"))
      changes = (p["changes"] || {}).to_h.slice(*EDITABLE.keys)
      base = (p["base"] || {}).to_h
      clashes = []
      changes.each do |field, value|
        current = comparable(item, field, item.public_send(field))
        next unless base.key?(field) && comparable(item, field, base[field]) != current && comparable(item, field, value) != current
        clashes << { "field" => field, "label" => EDITABLE[field], "yours" => shown(item, field, value), "theirs" => shown(item, field, item.public_send(field)) }
        changes.delete(field)
      end
      changes["category_id"] = (@org.categories.find(changes["category_id"]).id if changes["category_id"].present?) if changes.key?("category_id")
      item.assign_attributes(changes)
      item.save or raise ArgumentError, item.errors.full_messages.to_sentence
      Array(p["barcodes_removed"]).each { |value| item.item_barcodes.find_by(value:)&.destroy! }
      Array(p["barcodes_added"]).map(&:to_s).map(&:strip).compact_blank.each do |value|
        next if item.item_barcodes.exists?(value:)
        barcode = item.item_barcodes.build(organization: @org, value:)
        clashes << { "field" => "barcode", "label" => "Barcode", "yours" => value, "theirs" => barcode.errors.full_messages.to_sentence } unless barcode.save
      end
      AuditEvent.record_changes("item.updated", item, organization: @org, user: @membership.user)
      data = { "item_id" => item.id, "applied" => changes.keys }
      return data if clashes.empty?
      data.merge("clashes" => clashes, "message" => "Left as someone else changed it: " +
        clashes.map { |c| c["field"] == "barcode" ? "barcode #{c["yours"]} (#{c["theirs"]})" : "#{c["label"]} (you entered “#{c["yours"]}”, it's “#{c["theirs"]}”)" }.join("; "))
    end

    def comparable(item, field, value)
      return value.presence && Quantity.to_api(value) if %w[min_quantity reorder_quantity].include?(field)
      value.to_s.strip
    end

    def shown(item, field, value)
      return @org.categories.find_by(id: value)&.name || "no category" if field == "category_id"
      return value.blank? ? "none" : Quantity.format(value, item) if %w[min_quantity reorder_quantity].include?(field)
      value.to_s.strip.presence || "blank"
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
