module Inventory
  # Undo (ADR-076): after Use, Waste, Move, Update stock, Use kit and Check out, the toast offers to take the change
  # back for 30 seconds, to the person who made it. The ledger is append-only, so undoing posts a reversal of each
  # transaction the save made ("Undone by …", Inventory::Reversal), withdraws an approval request still waiting and marks
  # a check-out undone; nothing is edited or deleted, and an audit entry says who undid what. Refused, with a reason:
  #
  # * someone else's change, or one more than 30 seconds old (and a little more for a slow connection);
  # * stock of that item at those places has changed since (a count, another use, a move): reversing it would be wrong;
  # * the person can't make that change there any more, or the reversal would itself need approval. Approval rules
  #   aren't bypassed: a request still waiting is withdrawn, and one already approved is the approver's to reverse.
  #
  # The toast carries a signed token naming what the save made (Undo.token), so nobody can undo a change by its id.
  class Undo
    class Refused < StandardError; end

    WINDOW = 30.seconds
    # Between the save and the tap: the redirect, the page drawing, a slow connection.
    GRACE = 15.seconds
    KINDS = %w[adjustment transfer checkout].freeze
    TOO_LATE = "Too late to undo: that was more than 30 seconds ago. Put it right on Update stock, or ask a manager to " \
               "reverse it in Activity.".freeze

    def self.verifier = Rails.application.message_verifier("magpie-undo")

    # What a save made, signed for the toast; nil when there's nothing to undo.
    def self.token(user:, organization:, transactions: [], requests: [], checkouts: [])
      t, r, c = [ transactions, requests, checkouts ].map { |records| records.compact.map(&:id).uniq }
      return nil if [ t, r, c ].all?(&:empty?)
      verifier.generate({ "u" => user.id, "o" => organization.id, "t" => t, "r" => r, "c" => c }, purpose: :undo, expires_in: WINDOW + GRACE)
    end

    def self.from_token(token, actor:)
      data = begin
        verifier.verified(token.to_s, purpose: :undo)
      rescue ActiveSupport::MessageVerifier::InvalidSignature, ArgumentError
        nil
      end
      raise Refused, TOO_LATE unless data.is_a?(Hash)
      unless data["u"] == actor.user_id && data["o"] == actor.organization_id
        raise Refused, "Only the person who made a change can undo it."
      end
      org = actor.organization
      new(actor:, transactions: org.stock_transactions.where(id: data["t"]).includes(:reversal, stock_movements: %i[item location]).order(:id).to_a,
          requests: org.adjustment_requests.where(id: data["r"]).includes(:item, :decided_by).to_a,
          checkouts: org.checkouts.where(id: data["c"]).includes(:person).to_a)
    end

    attr_reader :reversals

    def initialize(actor:, transactions: [], requests: [], checkouts: [])
      @actor, @transactions, @requests, @checkouts = actor, transactions, requests, checkouts
      @organization = actor.organization
      @reversals = []
    end

    # Undoes it all or none of it, and says what it put back.
    def call
      check!
      withdrawn = []
      ActiveRecord::Base.transaction do
        @transactions.each do |txn|
          result = Reversal.call(transaction: txn, actor: @actor, note: "Undone by #{@actor.user.name}", permission: Ledger::PERMISSIONS.fetch(txn.kind))
          raise Refused, "That's already been undone." if result.replayed?
          @reversals << result.stock_transaction
        end
        @requests.select(&:pending?).each do |request|
          AdjustmentApproval.cancel!(request:, actor: @actor)
          withdrawn << request
        end
        @checkouts.each { |checkout| checkout.update!(status: "undone") }
        message = summary(withdrawn)
        AuditEvent.record("stock.undone", organization: @organization, user: @actor.user, auditable: @transactions.first || @requests.first,
                          data: { note: "Undone by #{@actor.user.name}: #{message}", transaction_ids: @transactions.map(&:id),
                                  reversal_ids: @reversals.map(&:id), request_ids: withdrawn.map(&:id), checkout_ids: @checkouts.map(&:id) })
        @message = "Undone. #{message}"
      end
      @message
    end

    private

    def check!
      @transactions.each { |txn| check_transaction!(txn) }
      @requests.each { |request| check_request!(request) }
      @checkouts.each { |checkout| check_checkout!(checkout) }
      raise Refused, "There's nothing left to undo." if @transactions.empty? && @requests.none?(&:pending?) && @checkouts.empty?
    end

    def check_transaction!(txn)
      raise Refused, "Only the person who made a change can undo it." unless txn.user_id == @actor.user_id
      raise Refused, "That's already been undone." if txn.reversed?
      raise Refused, "That change can't be undone here. Ask a manager to reverse it in Activity." unless undoable?(txn)
      raise Refused, TOO_LATE if txn.created_at < (WINDOW + GRACE).ago

      movements = txn.stock_movements.to_a
      permission = Ledger::PERMISSIONS.fetch(txn.kind)
      movements.map(&:location).uniq.each do |location|
        raise Refused, "You can't change stock at #{label(location)} any more, so it can't be undone." unless @actor.can?(permission, location:)
      end
      if (moved = changed_since(txn, movements))
        raise Refused, "#{moved.item.name} at #{label(moved.location)} has changed since, so undoing would be wrong. Put it right on Update stock."
      end
      return unless txn.kind == "adjustment"
      movements.each do |m|
        if AdjustmentApproval.required?(organization: @organization, actor: @actor, location: m.location, quantity_change: -m.quantity_delta, item: m.item)
          raise Refused, "Undoing this would need approval now. Put it right on Update stock, which sends it for approval."
        end
      end
    end

    # Made by a person's own save: not one an approver posted for them (its source is the request) or a count's.
    # A put-away's source is its delivery.
    def undoable?(txn)
      KINDS.include?(txn.kind) && (txn.source_id.nil? || (txn.kind == "transfer" && txn.source_type == "Receipt"))
    end

    # A later movement of the same item at a place this change touched (a count, another use, a move), other than
    # the transactions being undone together.
    def changed_since(txn, movements)
      places = movements.to_set { |m| [ m.item_id, m.location_id ] }
      StockMovement.where(organization_id: @organization.id, item_id: places.map(&:first).uniq)
                   .where("stock_movements.id > ?", movements.map(&:id).max)
                   .where.not(stock_transaction_id: @transactions.map(&:id))
                   .includes(:item, :location).order(:id)
                   .find { |m| places.include?([ m.item_id, m.location_id ]) }
    end

    def check_request!(request)
      raise Refused, "Only the person who asked can withdraw #{request.reference}." unless request.requested_by_id == @actor.user_id
      return unless request.approved?
      raise Refused, "#{request.decided_by&.name || 'A manager'} has already approved #{request.reference}. Ask them to reverse it in Activity."
    end

    def check_checkout!(checkout)
      unless checkout.checked_out_by_id == @actor.user_id && @transactions.any? { |t| t.id == checkout.checkout_transaction_id }
        raise Refused, "Only the person who checked it out can undo it."
      end
      return if checkout.status == "out" && checkout.returned_quantity.zero? && checkout.lost_quantity.zero?
      raise Refused, "#{checkout.item.name} has been checked back in since, so it can't be undone."
    end

    # "Put back 2 ea of Oil filter at Aisle 01 › Shelf A and 38 L of Engine oil at Bulk oil room."
    def summary(withdrawn)
      put_back, taken_out, moved_back = [], [], []
      @transactions.each do |txn|
        movements = txn.stock_movements.to_a
        if txn.kind == "transfer"
          movements.select { |m| m.quantity_delta.negative? }.each do |m|
            moved_back << "#{Quantity.format(-m.quantity_delta, m.item)} of #{m.item.name} back to #{label(m.location)}"
          end
        else
          movements.each do |m|
            what = "#{Quantity.format(m.quantity_delta.abs, m.item)} of #{m.item.name}"
            m.quantity_delta.negative? ? put_back << "#{what} at #{label(m.location)}" : taken_out << "#{what} back out of #{label(m.location)}"
          end
        end
      end
      sentences = []
      sentences << "Put back #{put_back.to_sentence}." if put_back.any?
      sentences << "Took #{taken_out.to_sentence}." if taken_out.any?
      sentences << "Moved #{moved_back.to_sentence}." if moved_back.any?
      @checkouts.each { |checkout| sentences << "It's no longer checked out to #{checkout.holder_name}." }
      if withdrawn.any?
        sentences << "Withdrew #{withdrawn.map(&:reference).to_sentence}, so #{withdrawn.one? ? "it won't change" : "they won't change"} stock."
      end
      sentences.join(" ")
    end

    def label(location) = (@labels ||= Locations::Labels.new(@organization)).short(location)
  end
end
