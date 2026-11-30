# Stripe webhooks: signature verified with the endpoint secret (Stripe's
# timestamp tolerance rejects replays of old payloads) and each event id is
# processed at most once.
module Webhooks
  class StripeController < ActionController::API
    def create
      return head(:not_found) unless Billing.configured? && Billing.webhook_secret.present?
      event = Stripe::Webhook.construct_event(request.raw_post, request.headers["Stripe-Signature"], Billing.webhook_secret)
      Billing::WebhookHandler.call(event)
      head :ok
    rescue JSON::ParserError, Stripe::SignatureVerificationError
      head :bad_request
    end
  end
end
