module Settings
  class BillingController < BaseController
    not_in_demo :checkout, :portal # ADR-035: shared logins
    before_action -> { authorize!("billing.manage") }

    def show
      @organization = current_organization
      @plans = Plan.all
      @usage = Entitlements::USAGE.keys.index_with { |k| [ current_organization.usage(k), current_organization.entitlement(k) ] }
    end

    def checkout
      plan = Plan.find(params[:plan])
      return redirect_to(settings_billing_path, alert: "Online billing isn't set up for this deployment.", status: :see_other) unless Billing.configured?
      url = Billing.checkout_url(organization: current_organization, plan:, user: current_user,
                                 success_url: settings_billing_url(checkout: "success"), cancel_url: settings_billing_url)
      redirect_to url, allow_other_host: true, status: :see_other
    rescue Stripe::StripeError, ArgumentError => e
      redirect_to settings_billing_path, alert: "Couldn't start checkout: #{e.message}", status: :see_other
    end

    def portal
      return redirect_to(settings_billing_path, alert: "Online billing isn't set up for this deployment.", status: :see_other) unless Billing.configured?
      redirect_to Billing.portal_url(organization: current_organization, return_url: settings_billing_url), allow_other_host: true, status: :see_other
    rescue Stripe::StripeError, ArgumentError => e
      redirect_to settings_billing_path, alert: e.message, status: :see_other
    end
  end
end
