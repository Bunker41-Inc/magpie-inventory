# Stripe Billing integration: Checkout Sessions for subscriptions, the
# Customer Portal for self-service changes, and signed webhooks for state.
# Inactive (and hidden) until a Stripe key is configured (stripe.secret_key in
# the credentials, or STRIPE_SECRET_KEY, which wins), and always during the
# free beta (ADR-037). Use a restricted API key with only the permissions this
# needs.
module Billing
  module_function

  def secret_key = ENV["STRIPE_SECRET_KEY"].presence || Rails.application.credentials.dig(:stripe, :secret_key).presence
  def configured? = secret_key.present? && !Beta.enabled?
  def webhook_secret = ENV["STRIPE_WEBHOOK_SECRET"].presence || Rails.application.credentials.dig(:stripe, :webhook_secret).presence

  def client
    @client ||= Stripe::StripeClient.new(secret_key || raise(KeyError, "No Stripe secret key configured"))
  end

  def checkout_url(organization:, plan:, user:, success_url:, cancel_url:)
    raise ArgumentError, "This plan can't be purchased online" unless plan.purchasable?
    params = {
      mode: "subscription",
      line_items: [ { price: plan.stripe_price_id, quantity: 1 } ],
      success_url:, cancel_url:,
      client_reference_id: organization.id.to_s,
      allow_promotion_codes: true,
      integration_identifier: "magpie-org-subscription-#{Array.new(8) { ('a'..'z').to_a.sample }.join}"
    }
    trial = Plan.config[:trial_days].to_i
    params[:subscription_data] = { trial_period_days: trial } if trial.positive? && organization.stripe_subscription_id.nil?
    if organization.stripe_customer_id
      params[:customer] = organization.stripe_customer_id
    else
      params[:customer_email] = user.email
    end
    client.v1.checkout.sessions.create(params).url
  end

  def portal_url(organization:, return_url:)
    raise ArgumentError, "No billing account yet" unless organization.stripe_customer_id
    client.v1.billing_portal.sessions.create({ customer: organization.stripe_customer_id, return_url: }).url
  end

  def plan_for_price(price_id) = Plan.all.find { |p| p.stripe_price_id == price_id }
end
