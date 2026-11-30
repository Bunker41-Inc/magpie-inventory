# One-tap sign-in on the demo site (ADR-035): signs in as one of the shared
# example logins (Demo::BUSINESSES) and opens that business. Nothing else can
# be signed into this way, and the route only exists with DEMO_SITE=1.
class DemoSessionsController < ApplicationController
  skip_before_action :authenticate_user!
  rate_limit to: 30, within: 1.minute, with: -> { redirect_to new_user_session_path, alert: "Slow down a little and try again." }

  def create
    raise ActionController::RoutingError, "Not found" unless Demo.enabled?
    business, login = Demo.find(params[:business], params[:login])
    user = login && User.find_by(email: login.email)
    organization = user&.organizations&.find_by(name: business.name)
    return redirect_to(new_user_session_path, alert: "That demo is being rebuilt. Try again in a few minutes.") unless organization
    user.update_column(:last_organization_id, organization.id)
    sign_in(:user, user)
    redirect_to organization_root_path(organization), notice: "You're #{login.label.downcase == 'owner' ? 'the owner' : "a #{login.label.downcase}"} at #{business.name}. Everyone trying the demo shares this login."
  end
end
