class UserSessionsController < ApplicationController
  not_in_demo # ADR-035: shared logins
  def destroy
    session_record = current_user.user_sessions.active.find(params[:id])
    session_record.revoke!
    AuditEvent.record("user.session_revoked", organization: nil, data: { session_id: session_record.id })
    redirect_to security_account_path, notice: "Signed out of that device.", status: :see_other
  end

  def destroy_others
    current_user.user_sessions.active.where.not(id: Current.user_session&.id).update_all(revoked_at: Time.current)
    current_user.forget_me!
    AuditEvent.record("user.other_sessions_revoked", organization: nil)
    redirect_to security_account_path, notice: "Signed out of all other devices.", status: :see_other
  end
end
