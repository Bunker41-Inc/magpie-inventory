module Inventory
  # Approval workflow for stock adjustments (organization setting
  # `require_adjustment_approval`).
  #
  # * Who waits: people without `stock.approve_adjustments` at the location.
  #   Approvers' own changes post directly.
  # * Optional limits, in units (`adjustment_approval_threshold`) and in money
  #   (`adjustment_approval_value_threshold`: the change's quantity × the
  #   item's cost, ADR-079). With neither, every change waits. With one or
  #   both, a change waits when it's over either; within them it posts
  #   directly. An item with no cost can't be judged in money: with only a
  #   money limit its changes wait, and with a units limit too, units decide.
  # * Covers add / remove / set from the adjustment form, the API, offline sync
  #   and starting stock on new items. Counts, receiving, check-outs and moves
  #   have their own controls and are not affected.
  # * Approval posts one ledger transaction (idempotent per request) applying
  #   the difference recorded at request time, so stock that moved while the
  #   request waited is preserved, never overwritten.
  module AdjustmentApproval
    class Error < StandardError; end

    PERMISSION = "stock.approve_adjustments".freeze
    BULK_LIMIT = 100

    # Outcome of approving several requests at once. `failed` holds
    # [request, message] pairs for requests that stayed as they were.
    BulkResult = Struct.new(:approved, :failed)

    module_function

    def required?(organization:, actor:, location:, quantity_change:, item:)
      return false unless organization.require_adjustment_approval
      return false if quantity_change.nil? || quantity_change.zero?
      return false if actor.can?(PERMISSION, location:)
      over_limit?(organization, quantity_change, item)
    end

    # Over a limit the organization set, or any change when it set none.
    def over_limit?(organization, quantity_change, item)
      units, money = organization.adjustment_approval_threshold, organization.adjustment_approval_value_threshold
      return true if units.nil? && money.nil?
      return true if units && quantity_change.abs > units
      return false if money.nil?
      cost = item&.cost
      return units.nil? if cost.nil? # can't be judged in money: units decide, or it waits
      quantity_change.abs * cost > money
    end

    # The change's value at the item's cost, or nil without one.
    def value(quantity_change, item) = item&.cost && quantity_change.abs * item.cost

    # The organization's rule in words, for the adjustment form and Settings: "Changes of more than 5 units or worth
    # more than $200.00 need approval".
    def rule_in_words(organization)
      units, money = organization.adjustment_approval_threshold, organization.adjustment_approval_value_threshold
      limits = [ ("more than #{Quantity.to_api(units)} units" if units), ("worth more than #{Money.format(money, organization.currency)}" if money) ].compact
      limits.empty? ? "Changes need approval" : "Changes of #{limits.join(' or ')} need approval"
    end

    # Shown on the adjustment form so nobody is surprised.
    def notice_for(organization:, actor:, location:)
      return nil unless organization.require_adjustment_approval && location
      return nil if actor.can?(PERMISSION, location:)
      "#{rule_in_words(organization).sub(' need approval', ' here need approval')} before stock changes."
    end

    # Records a request. Idempotent by key: a retry returns the same request.
    # Returns [request, replayed].
    def submit!(organization:, actor:, idempotency_key:, attributes:)
      if (existing = organization.adjustment_requests.find_by(idempotency_key:))
        return [ existing, true ]
      end
      request = organization.adjustment_requests.create!(**attributes, requested_by: actor.user, idempotency_key:)
      AuditEvent.record("adjustment_request.submitted", organization:, user: actor.user, auditable: request,
                        data: { item_id: request.item_id, location_id: request.location_id, quantity_change: request.quantity_change.to_s("F") })
      after_commit { notify_approvers(request) ; publish(request) }
      [ request, false ]
    rescue ActiveRecord::RecordNotUnique
      [ organization.adjustment_requests.find_by!(idempotency_key:), true ]
    end

    # `notify: false` leaves telling the requester to the caller (bulk approval
    # sends one message per requester instead of one per request).
    def approve!(request:, actor:, note: nil, notify: true)
      authorize!(request, actor)
      request.with_lock do
        raise Error, "This request is already #{request.status_label.downcase}" unless request.pending?
        raise Error, "Someone else needs to approve a change you requested" if own_request?(request, actor)
        adjustment = adjustment_for(request, actor)
        adjustment.save or raise Error, adjustment.errors.full_messages.to_sentence
        request.update!(status: "approved", decided_by: actor.user, decided_at: Time.current, decision_note: note.to_s.strip.presence,
                        stock_transaction: adjustment.result.stock_transaction)
      end
      decided(request, actor, "approved", notify:)
    end

    # Approves each request on its own, oldest first (so stock is used in the
    # order it was asked for). One that can't be approved -- decided meanwhile,
    # the approver's own, not enough stock left -- stays pending and is
    # reported; the others still apply. Each requester gets one notification.
    def approve_many!(requests:, actor:, note: nil)
      result = BulkResult.new([], [])
      requests.sort_by { |r| [ r.created_at, r.id ] }.each do |request|
        result.approved << approve!(request:, actor:, note:, notify: false)
      rescue Error, Authorization::NotAuthorized => e
        result.failed << [ request, e.message ]
      end
      result
    ensure
      notify_requesters_of_bulk(result.approved, actor) if result&.approved&.any?
    end

    def reject!(request:, actor:, reason:)
      authorize!(request, actor)
      raise Error, "Say why it's being rejected" if reason.to_s.strip.blank?
      request.with_lock do
        raise Error, "This request is already #{request.status_label.downcase}" unless request.pending?
        request.update!(status: "rejected", decided_by: actor.user, decided_at: Time.current, decision_note: reason.to_s.strip)
      end
      decided(request, actor, "rejected")
    end

    # The requester withdraws their own pending request.
    def cancel!(request:, actor:)
      raise Authorization::NotAuthorized, "Only the person who asked can withdraw this request" unless request.requested_by_id == actor.user_id
      request.with_lock do
        raise Error, "This request is already #{request.status_label.downcase}" unless request.pending?
        request.update!(status: "cancelled", decided_by: actor.user, decided_at: Time.current)
      end
      AuditEvent.record("adjustment_request.cancelled", organization: request.organization, user: actor.user, auditable: request)
      publish(request)
      request
    end

    def can_review?(request, membership) = membership.can?(PERMISSION, location: request.location)

    def own_request?(request, membership)
      request.requested_by_id == membership.user_id && !request.organization.allow_self_approval
    end

    # ---- internals ------------------------------------------------------------

    def authorize!(request, actor)
      unless actor.organization_id == request.organization_id && can_review?(request, actor)
        raise Authorization::NotAuthorized, "You can't approve stock changes at #{request.location.name}"
      end
    end

    # Rebuilds the change as a delta adjustment posted by the approver.
    def adjustment_for(request, actor)
      change = request.change == "set" ? (request.increase? ? "add" : "remove") : request.change
      adjustment = Adjustment.new(
        change:, quantity: request.quantity_change.abs.to_s("F"),
        reason: request.change == "set" ? "correction" : request.reason,
        note: [ request.note.presence, "Requested by #{request.requested_by.name} (#{request.reference})" ].compact.join(" — "),
        lot_number: request.lot_number, lot_expires_on: request.lot_expires_on, serial_numbers: request.serial_numbers.join("\n")
      )
      adjustment.organization = request.organization
      adjustment.actor = actor
      adjustment.item = request.item
      adjustment.location = request.location
      adjustment.lot = request.lot
      adjustment.unit_ids = request.item_unit_ids
      adjustment.job_reference = request.job_reference
      adjustment.idempotency_key = "adjustment-request:#{request.id}"
      adjustment.approving = request
      adjustment
    end

    def decided(request, actor, action, notify: true)
      AuditEvent.record("adjustment_request.#{action}", organization: request.organization, user: actor.user, auditable: request,
                        data: { stock_transaction_id: request.stock_transaction_id, note: request.decision_note })
      notify_requester(request) if notify
      Alerts::Notifier.settle!(organization: request.organization, kind: "approval_needed", url_path: request.url_path)
      publish(request)
      request
    end

    def notify_approvers(request)
      approvers = request.organization.memberships.active.includes(:role, :user)
                         .select { |m| can_review?(request, m) && !own_request?(request, m) && m.user_id != request.requested_by_id }
                         .map(&:user)
      Alerts::Notifier.deliver(organization: request.organization, users: approvers, kind: "approval_needed",
                               title: "#{request.item.name}: #{request.summary} needs approval",
                               body: "#{request.location.path_name} · #{request.reason_label} · asked by #{request.requested_by.name}",
                               url_path: request.url_path)
    end

    def notify_requester(request)
      verb = request.approved? ? "approved" : "rejected"
      Alerts::Notifier.deliver(organization: request.organization, users: [ request.requested_by ], kind: "approval_decided",
                               title: "#{request.decided_by.name} #{verb} #{request.reference}: #{request.item.name} #{request.summary.downcase}",
                               body: request.decision_note, url_path: request.url_path)
    end

    def notify_requesters_of_bulk(approved, actor)
      approved.group_by(&:requested_by).each do |requester, requests|
        next notify_requester(requests.first) if requests.one?
        Alerts::Notifier.deliver(organization: actor.organization, users: [ requester ], kind: "approval_decided",
                                 title: "#{actor.user.name} approved #{requests.size} of your stock requests",
                                 body: requests.map { |r| "#{r.reference}: #{r.item.name} #{r.summary.downcase}" }.join(" · ").truncate(500),
                                 url_path: "/adjustment_requests?tab=mine")
      end
    end

    def publish(request)
      Webhooks.publish(request.organization, "adjustment_request.status_changed", {
        id: request.id, reference: request.reference, status: request.status, item_id: request.item_id,
        location_id: request.location_id, change: request.change, quantity_change: Quantity.to_api(request.quantity_change),
        requested_by_user_id: request.requested_by_id, decided_by_user_id: request.decided_by_id,
        stock_transaction_id: request.stock_transaction_id
      })
    end

    # Notifications and webhooks only once the request is really saved (the
    # caller may roll back, e.g. when creating an item fails).
    def after_commit(&block)
      ActiveRecord.after_all_transactions_commit(&block)
    end
  end
end
