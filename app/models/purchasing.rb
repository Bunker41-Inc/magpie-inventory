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
        raise Error, "Someone else needs to approve an order you submitted" if po.own_submission?(actor)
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

    # Placed with the vendor some other way (phone, their website, the PDF by hand). It's expected on `expected_on`,
    # or else after the vendor's lead time from today (ADR-074), so a late delivery shows up as late.
    def mark_ordered!(po:, actor:, expected_on: nil)
      authorize!(actor, "purchasing.manage")
      place!(po, expected_on)
      audit(po, actor, "ordered")
      po
    end

    # "Email to vendor" (ADR-074): the PDF to the address on the vendor's record (never one typed in), a copy to the
    # sender, and the order is marked ordered as above.
    def email_to_vendor!(po:, actor:, expected_on: nil)
      authorize!(actor, "purchasing.manage")
      address = po.vendor.email
      raise Error, "#{po.vendor.name} has no email address. Add one on the vendor's page to email orders from here." if address.blank?
      place!(po, expected_on, emailed_at: Time.current, emailed_to: address)
      PurchaseOrderMailer.with(purchase_order: po, sender: actor.user).to_vendor.deliver_later
      audit(po, actor, "ordered", emailed_to: address)
      po
    end

    def place!(po, expected_on, **attrs)
      po.with_lock do
        raise Error, "The order must be approved before it's placed" unless po.approved?
        po.update!(status: "ordered", ordered_at: Time.current, expected_on: expected_on.presence || po.expected_when_placed(po.organization.zone.today), **attrs)
      end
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
      OnOrder.changed!(po.organization, short.keys) # what didn't come is no longer on order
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
      OnOrder.changed!(po.organization, po.lines.map(&:item_id))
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
