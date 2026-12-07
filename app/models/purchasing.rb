module Purchasing
  class Error < StandardError; end

  # Status changes other than receiving. Each enforces state and permission.
  module Workflow
    module_function

    def submit!(po:, actor:)
      authorize!(actor, "purchasing.manage")
      raise Error, "Add at least one line first" if po.lines.empty?
      po.with_lock do
        raise Error, "Only drafts can be submitted" unless po.draft?
        target = po.approval_required? ? "pending_approval" : "approved"
        po.update!(status: target, submitted_by: actor.user, submitted_at: Time.current,
                   **(target == "approved" ? { approved_at: Time.current } : {}))
      end
      audit(po, actor, "submitted")
      Alerts::Notifier.purchase_approval_needed(po) if po.pending_approval?
      po
    end

    def approve!(po:, actor:)
      authorize!(actor, "purchasing.approve")
      po.with_lock do
        raise Error, "This order isn't waiting for approval" unless po.pending_approval?
        if po.submitted_by_id == actor.user_id && !po.organization.allow_self_approval
          raise Error, "Someone else needs to approve an order you submitted"
        end
        po.update!(status: "approved", approved_by: actor.user, approved_at: Time.current)
      end
      audit(po, actor, "approved")
      settle_approval(po)
      po
    end

    def reject!(po:, actor:, reason:)
      authorize!(actor, "purchasing.approve")
      raise Error, "Say why it's being sent back" if reason.blank?
      po.with_lock do
        raise Error, "This order isn't waiting for approval" unless po.pending_approval?
        po.update!(status: "draft", notes: [ po.notes, "Sent back: #{reason}" ].compact_blank.join("\n"))
      end
      audit(po, actor, "rejected", reason:)
      settle_approval(po)
      po
    end

    def mark_ordered!(po:, actor:)
      authorize!(actor, "purchasing.manage")
      po.with_lock do
        raise Error, "The order must be approved before it's placed" unless po.approved?
        po.update!(status: "ordered", ordered_at: Time.current)
      end
      audit(po, actor, "ordered")
      po
    end

    # Anything not received is no longer expected: it's recorded on each line
    # as short (and stops counting as on order, so it can be reordered).
    def close!(po:, actor:)
      authorize!(actor, "purchasing.manage")
      short = {}
      po.with_lock do
        raise Error, "Only partly or fully received orders can be closed" unless po.partially_received? || po.received?
        po.lines.each do |line|
          next unless line.outstanding.positive?
          short[line.item_id] = Quantity.to_api(line.outstanding)
          PurchaseOrderLine.where(id: line.id).update_all(quantity_short: line.outstanding, updated_at: Time.current)
        end
        po.update!(status: "closed", closed_at: Time.current)
      end
      po.lines.reset
      audit(po, actor, "closed", **(short.any? ? { short: } : {}))
      po
    end

    def cancel!(po:, actor:)
      authorize!(actor, "purchasing.manage")
      po.with_lock do
        raise Error, "Orders with receipts can't be cancelled — close them instead" unless po.cancellable?
        po.update!(status: "cancelled", cancelled_at: Time.current)
      end
      audit(po, actor, "cancelled")
      settle_approval(po)
      po
    end

    def settle_approval(po) = Alerts::Notifier.settle!(organization: po.organization, kind: "approval_needed", url_path: "/purchase_orders/#{po.id}")

    def authorize!(actor, permission)
      raise Authorization::NotAuthorized unless actor&.can?(permission)
    end

    def audit(po, actor, verb, **data)
      AuditEvent.record("purchase_order.#{verb}", organization: po.organization, user: actor.user, auditable: po, data:)
      Webhooks.publish(po.organization, "purchase_order.status_changed", { purchase_order_id: po.id, reference: po.reference, status: po.status })
    end
  end
end
