# On the public demo site (Demo.enabled?, ADR-035) logins are shared, so
# actions that could lock other visitors out, reach real people, spend money
# or show one visitor's uploads as an account's face are turned off:
#
#   not_in_demo :create, :destroy
#
# The page says why instead of failing.
module DemoSite
  extend ActiveSupport::Concern

  MESSAGE = "That's turned off on the demo site, where everyone shares these logins. It works in your own account.".freeze

  class_methods do
    def not_in_demo(*actions)
      before_action(:refuse_on_demo_site, **(actions.any? ? { only: actions } : {}))
    end
  end

  private

  def refuse_on_demo_site
    return unless Demo.enabled?
    fallback = current_organization ? dashboard_path : (user_signed_in? ? root_path : new_user_session_path)
    redirect_back fallback_location: fallback, alert: MESSAGE, status: (request.get? || request.head? ? :found : :see_other)
  end
end
