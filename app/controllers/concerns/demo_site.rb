# Shared logins: everyone on the public demo site (Demo.enabled?, ADR-035), and the demo account on the real site
# (User#demo?, ADR-046). Actions that could lock other visitors out, reach real people, spend money or put one
# visitor's upload in front of everyone are turned off:
#
#   not_in_demo :create, :destroy
#
# The page says why instead of failing. The demo account's visitors also get a cap on how many changes each can
# make, so a script can't flood an account anyone can sign in to.
module DemoSite
  extend ActiveSupport::Concern

  MESSAGE = "That's turned off on the demo site, where everyone shares these logins. It works in your own account.".freeze
  ACCOUNT_MESSAGE = "That's turned off in the demo account, which everyone trying it shares. It works in an account of your own.".freeze
  FLOOD_MESSAGE = "That's a lot of changes at once for the shared demo account. Wait a minute and try again.".freeze

  included do
    helper_method :shared_login?, :demo_account?
    rate_limit to: 120, within: 1.minute, name: "demo-account-minute", scope: "demo-account",
               if: :demo_account_write?, with: -> { refuse_demo_flood }
    rate_limit to: 1500, within: 1.hour, name: "demo-account-hour", scope: "demo-account",
               if: :demo_account_write?, with: -> { refuse_demo_flood }
  end

  class_methods do
    def not_in_demo(*actions)
      before_action(:refuse_on_demo_site, **(actions.any? ? { only: actions } : {}))
    end

    # Only the demo account (ADR-046), for settings the demo site leaves on for trying but that would change what
    # every visitor to the shared account sees.
    def not_in_demo_account(*actions)
      before_action(:refuse_in_demo_account, **(actions.any? ? { only: actions } : {}))
    end
  end

  private

  def demo_account? = current_user&.demo? || false
  def shared_login? = Demo.enabled? || demo_account?

  def demo_account_write? = !request.get? && !request.head? && demo_account?

  def refuse_on_demo_site
    return unless shared_login?
    refuse_in_demo(demo_account? && !Demo.enabled? ? ACCOUNT_MESSAGE : MESSAGE)
  end

  def refuse_in_demo_account
    refuse_in_demo(ACCOUNT_MESSAGE) if demo_account?
  end

  def refuse_demo_flood
    return render(json: { error: { code: "rate_limited", message: FLOOD_MESSAGE } }, status: :too_many_requests) if request.format.json?
    refuse_in_demo(FLOOD_MESSAGE)
  end

  def refuse_in_demo(message)
    fallback = current_organization ? dashboard_path : (user_signed_in? ? root_path : new_user_session_path)
    redirect_back fallback_location: fallback, alert: message, status: (request.get? || request.head? ? :found : :see_other)
  end
end
