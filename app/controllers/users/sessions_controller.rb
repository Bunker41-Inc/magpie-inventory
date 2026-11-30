class Users::SessionsController < Devise::SessionsController
  layout "auth"
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_user_session_path, alert: "Too many attempts. Please wait a few minutes and try again." }

  # Accounts with two-step verification: a correct password leads to the code
  # step instead of signing in. Wrong passwords go through Devise as usual
  # (failed-attempt counting and lockout still apply).
  def create
    email = params.dig(:user, :email).to_s.strip.downcase
    user = User.find_for_authentication(email:)
    if user&.otp_enabled? && user.active_for_authentication? && user.valid_password?(params.dig(:user, :password).to_s)
      reset_session_keep_return_to
      session[:otp_user_id] = user.id
      session[:otp_started_at] = Time.current.to_i
      session[:otp_remember] = params.dig(:user, :remember_me)
      redirect_to users_two_factor_path
    else
      super
    end
  end

  private

  def reset_session_keep_return_to
    return_to = session["user_return_to"]
    reset_session
    session["user_return_to"] = return_to if return_to
  end
end
