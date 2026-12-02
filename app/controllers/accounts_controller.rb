class AccountsController < ApplicationController
  not_in_demo :update, :update_password, :destroy # ADR-035: shared logins
  layout "auth"

  def show
    @user = current_user
  end

  def update
    @user = current_user
    if @user.update(params.expect(user: %i[name time_zone]))
      redirect_to account_path, notice: "Profile saved."
    else
      render :show, status: :unprocessable_content
    end
  end

  def preferences
    theme = params[:theme].presence_in(%w[system light dark]) || "system"
    current_user.update!(preferences: current_user.preferences.merge("theme" => theme))
    redirect_back fallback_location: account_path, status: :see_other
  end

  def security
    # The devices in use lately: a long list of old sessions hides the one you don't recognise.
    sessions = current_user.user_sessions.active
    @sessions = sessions.where(last_seen_at: 30.days.ago..).or(sessions.where(id: Current.user_session&.id)).order(last_seen_at: :desc).limit(20).to_a
    @older_sessions = sessions.count - @sessions.size
  end

  # Changing the password signs out every other session.
  def update_password
    @user = current_user
    if @user.update_with_password(params.expect(user: %i[current_password password password_confirmation]))
      current_user.user_sessions.active.where.not(id: Current.user_session&.id).update_all(revoked_at: Time.current)
      @user.forget_me!
      bypass_sign_in(@user)
      AuditEvent.record("user.password_changed", organization: nil)
      redirect_to security_account_path, notice: "Password changed. Other devices were signed out."
    else
      @sessions = current_user.user_sessions.active.order(last_seen_at: :desc)
      render :security, status: :unprocessable_content
    end
  end

  # Account deletion: blocked while the user is the only owner of an organization that isn't being deleted, even one
  # with nobody else in it, which would otherwise be left with nobody who can manage or delete it (User#sole_owner_organizations).
  def destroy
    unless current_user.valid_password?(params[:password].to_s)
      redirect_to account_path, alert: "That password isn't right.", status: :see_other and return
    end
    blocking = current_user.sole_owner_organizations
    if blocking.any?
      redirect_to account_path, alert: "You're the only owner of #{blocking.map(&:name).to_sentence}. Make someone else an owner, or delete #{blocking.one? ? "it" : "them"} in Settings, before deleting your account.", status: :see_other
    else
      user = current_user
      sign_out(user)
      user.anonymize!
      redirect_to root_path, notice: "Your account was deleted.", status: :see_other
    end
  end
end
