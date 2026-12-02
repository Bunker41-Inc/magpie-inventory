class Users::RegistrationsController < Devise::RegistrationsController
  not_in_demo :new, :create # ADR-035: shared logins
  # Without the public site, people join by invitation once the first account exists (PublicSite).
  before_action :refuse_closed_signup, only: %i[new create]
  layout "auth"
  rate_limit to: 5, within: 10.minutes, only: :create, with: -> { redirect_to new_user_registration_path, alert: "Too many sign-ups from this device. Please try again later." }
  before_action :configure_permitted_parameters

  # Profile editing lives in AccountsController.
  def edit = redirect_to(account_path)

  # From a business's page (ADR-036): set up as that kind of business afterwards.
  def new
    session[:signup_use_case] = params[:use_case] if Organization::USE_CASES.key?(params[:use_case].to_s)
    super
  end

  protected

  # The first account on a copy without the public site is whoever set the copy up, which may not have mail settings
  # yet to confirm it with, so it's confirmed straight away.
  def build_resource(hash = {})
    super
    resource.skip_confirmation! if !PublicSite.enabled? && !User.exists?
    resource.accept_current_terms if action_name == "create"
  end

  def configure_permitted_parameters
    # No time zone: people see their organization's clock until they pick one in
    # Your account. The device's zone goes to a new organization instead.
    devise_parameter_sanitizer.permit(:sign_up, keys: %i[name])
  end

  def refuse_closed_signup
    return if PublicSite.open_signup?
    redirect_to new_user_session_path, alert: "New accounts here are by invitation. Ask someone in your organization to invite you."
  end

  def after_sign_up_path_for(_user) = new_organization_path
  def after_inactive_sign_up_path_for(_user) = new_user_session_path
end
