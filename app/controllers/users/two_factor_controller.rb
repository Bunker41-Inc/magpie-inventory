# Second sign-in step for accounts with two-step verification. The password
# step stores only the user id and a timestamp in the session; the account is
# signed in after a valid code. Five wrong codes (or 5 minutes) restart sign-in.
class Users::TwoFactorController < ApplicationController
  skip_before_action :authenticate_user!
  layout "auth"
  rate_limit to: 10, within: 5.minutes, only: :create, with: -> { reset_and_restart("Too many attempts. Sign in again.") }

  MAX_ATTEMPTS = 5
  WINDOW = 5.minutes

  def show
    reset_and_restart("Please sign in again.") unless pending_user
  end

  def create
    user = pending_user or return reset_and_restart("Please sign in again.")
    if TwoFactor.verify!(user, params[:code])
      remember = session.delete(:otp_remember) == "1"
      clear_pending
      sign_in(:user, user)
      remember_me(user) if remember
      redirect_to after_sign_in_path_for(user), notice: "Signed in."
    else
      session[:otp_attempts] = session[:otp_attempts].to_i + 1
      return reset_and_restart("Too many wrong codes. Sign in again.") if session[:otp_attempts] >= MAX_ATTEMPTS
      flash.now[:alert] = "That code isn't right."
      render :show, status: :unprocessable_content
    end
  end

  private

  def pending_user
    return nil unless session[:otp_user_id] && session[:otp_started_at].to_i > WINDOW.ago.to_i
    user = User.find_by(id: session[:otp_user_id])
    user if user&.otp_enabled? && user.active_for_authentication?
  end

  def clear_pending = %i[otp_user_id otp_started_at otp_attempts otp_remember].each { |k| session.delete(k) }

  def reset_and_restart(message)
    clear_pending
    redirect_to new_user_session_path, alert: message
  end
end
