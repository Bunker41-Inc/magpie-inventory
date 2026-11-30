module Billing
  # Applies Stripe events. Organizations are resolved through Stripe objects
  # we stored (customer id / subscription id); the checkout session's
  # client_reference_id (set by us) links the first purchase. Data is never
  # deleted on cancellation — the organization just shows its billing state.
  class WebhookHandler
    HANDLED = %w[
      checkout.session.completed customer.subscription.created customer.subscription.updated customer.subscription.deleted
      invoice.paid invoice.payment_failed charge.dispute.created charge.refunded radar.early_fraud_warning.created
    ].freeze

    def self.call(event) = new(event).call

    def initialize(event)
      @event = event
      @object = event.data.object
    end

    def call
      return :ignored unless HANDLED.include?(@event.type)
      return :duplicate unless ProcessedWebhookEvent.first_time?("stripe", @event.id)
      send(:"handle_#{@event.type.tr('.', '_')}")
      :processed
    end

    private

    def handle_checkout_session_completed
      org = Organization.find_by(id: @object.client_reference_id) or return
      org.update!(stripe_customer_id: @object.customer, stripe_subscription_id: @object.subscription)
      sync_subscription(org, Billing.client.v1.subscriptions.retrieve(@object.subscription)) if @object.subscription
      audit(org, "billing.checkout_completed")
    end

    def handle_customer_subscription_created = sync_from_subscription
    def handle_customer_subscription_updated = sync_from_subscription

    def handle_customer_subscription_deleted
      org = org_for_customer(@object.customer) or return
      org.update!(subscription_status: "canceled", current_period_ends_at: nil)
      audit(org, "billing.subscription_canceled")
      notify_owners(org, "Your subscription was cancelled. Your data is kept — you can resubscribe any time.")
    end

    def handle_invoice_paid
      org = org_for_customer(@object.customer) or return
      org.update!(subscription_status: "active") if org.subscription_status.in?(%w[past_due unpaid incomplete])
    end

    def handle_invoice_payment_failed
      org = org_for_customer(@object.customer) or return
      audit(org, "billing.payment_failed", invoice: @object.id)
      notify_owners(org, "A subscription payment failed. Update your payment method in Plan & billing.")
    end

    def handle_charge_dispute_created = risk_event("billing.dispute_created", "A payment was disputed.")
    def handle_charge_refunded = risk_event("billing.charge_refunded", nil)
    def handle_radar_early_fraud_warning_created = risk_event("billing.early_fraud_warning", "Stripe flagged a payment as possibly fraudulent.")

    def risk_event(action, message)
      customer = @object.respond_to?(:customer) && @object.customer
      customer ||= (Billing.client.v1.charges.retrieve(@object.charge).customer if @object.respond_to?(:charge) && @object.charge)
      org = org_for_customer(customer) or return
      audit(org, action, object: @object.id)
      notify_owners(org, message) if message
    end

    def sync_from_subscription
      org = Organization.find_by(stripe_subscription_id: @object.id) || org_for_customer(@object.customer) or return
      sync_subscription(org, @object)
    end

    def sync_subscription(org, subscription)
      item = subscription.items.data.first
      plan = item && Billing.plan_for_price(item.price.id)
      period_end = item.respond_to?(:current_period_end) ? item.current_period_end : subscription.try(:current_period_end)
      org.update!(stripe_subscription_id: subscription.id, subscription_status: subscription.status,
                  plan_key: plan&.key || org.plan_key, trial_ends_at: subscription.trial_end && Time.zone.at(subscription.trial_end),
                  current_period_ends_at: period_end && Time.zone.at(period_end))
    end

    def org_for_customer(customer_id) = customer_id.present? ? Organization.find_by(stripe_customer_id: customer_id) : nil

    def audit(org, action, **data)
      AuditEvent.create!(organization: org, action:, data: data.merge(stripe_event: @event.id), created_at: Time.current)
    end

    def notify_owners(org, message)
      Alerts::Notifier.deliver(organization: org, users: Alerts::Notifier.members_with(org, "billing.manage"), kind: "approval_needed",
                               title: message, url_path: "/settings/billing")
    end
  end
end
