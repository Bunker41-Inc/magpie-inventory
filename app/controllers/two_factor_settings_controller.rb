class TwoFactorSettingsController < ApplicationController
  not_in_demo :create, :destroy # ADR-035: shared logins
  layout "auth"

  def new
    return redirect_to(security_account_path, notice: "Two-step verification is already on.") if current_user.otp_enabled?
    session[:pending_otp_secret] ||= TwoFactor.new_secret
    @secret = session[:pending_otp_secret]
  end

  def create
    secret = session[:pending_otp_secret]
    if secret && TwoFactor.verify_setup(secret, params[:code])
      current_user.update!(otp_secret: secret, otp_enabled_at: Time.current, otp_last_used_step: nil)
      session.delete(:pending_otp_secret)
      @backup_codes = TwoFactor.generate_backup_codes!(current_user)
      AuditEvent.record("user.two_factor_enabled", organization: nil)
      render :backup_codes
    else
      @secret = secret || (session[:pending_otp_secret] = TwoFactor.new_secret)
      flash.now[:alert] = "That code didn't match. Check the time on your phone and try the newest code."
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    unless current_user.valid_password?(params[:password].to_s) && TwoFactor.verify!(current_user, params[:code])
      return redirect_to(security_account_path, alert: "Password or code wasn't right.", status: :see_other)
    end
    current_user.update!(otp_secret: nil, otp_enabled_at: nil, otp_backup_code_digests: [], otp_last_used_step: nil)
    AuditEvent.record("user.two_factor_disabled", organization: nil)
    redirect_to security_account_path, notice: "Two-step verification is off.", status: :see_other
  end
end
