class OrganizationsController < ApplicationController
  layout "auth", except: :index
  before_action :refuse_new_organization_in_demo, only: %i[new create]

  def index
    @memberships = current_user.active_memberships.includes(organization: { logo_attachment: :blob }).sort_by { |m| m.organization.name.downcase }
    render layout: "auth"
  end

  def new
    @organization = Organization.new(use_case: session[:signup_use_case].presence_in(Organization::USE_CASES.keys) || "small_business")
  end

  def create
    rate_limit_organization_creation!
    if params[:sample] == "1"
      organization = Organizations::SampleData.create_for(current_user, time_zone: new_organization_zone)
      redirect_to organization_root_path(organization), notice: "This is a sample workspace with example data. Your real organizations are separate."
      return
    end

    @organization = Organizations::Setup.call(
      user: current_user, name: organization_params[:name], use_case: organization_params[:use_case],
      starter: organization_params[:starter] == "1", currency: organization_params[:currency].presence || "USD",
      time_zone: new_organization_zone
    )
    redirect_to "#{organization_root_path(@organization)}?welcome=1", notice: "#{@organization.name} is ready."
  rescue ActiveRecord::RecordInvalid => e
    @organization = e.record.is_a?(Organization) ? e.record : Organization.new(organization_params.slice(:name, :use_case))
    render :new, status: :unprocessable_content
  end

  private

  # The zone picked in Your account, or the device's (timezone_controller fills
  # it in on the form). Organizations::Setup falls back to UTC for anything unknown.
  def new_organization_zone = current_user.time_zone.presence || params[:time_zone].to_s.presence

  def organization_params
    params.expect(organization: %i[name use_case starter currency])
  end

  # The demo account has the one organization it's rebuilt with every night (ADR-046). Without it (a rebuild that
  # failed) there's nothing to open, so it signs out instead of offering to make one.
  def refuse_new_organization_in_demo
    return unless current_user.demo?
    return redirect_to(organizations_path, alert: DemoSite::ACCOUNT_MESSAGE) if current_user.active_memberships.exists?
    sign_out(current_user)
    redirect_to new_user_session_path, alert: "The demo account is being rebuilt. Try again in a few minutes."
  end

  # A user can't spin up unlimited tenants (abuse protection).
  def rate_limit_organization_creation!
    if current_user.memberships.where(created_at: 1.day.ago..).count >= 10
      raise Authorization::NotAuthorized, "You've created a lot of organizations today. Please try again tomorrow"
    end
  end
end
