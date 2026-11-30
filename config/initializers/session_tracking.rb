# Every sign-in creates a UserSession row; the browser session stores only its
# random token. On each request the row must still be active, so revoking a
# session (from Account › Security, password change, or membership removal)
# signs that device out immediately.
#
# The scoped warden session is read via raw_session: calling warden.session
# from these callbacks would re-run fetch (and these callbacks) recursively.
module SessionTracking
  KEY = "warden.user.user.session"

  def self.token(warden) = warden.raw_session[KEY]&.[]("session_token")

  def self.store(warden, token)
    (warden.raw_session[KEY] ||= {})["session_token"] = token
  end
end

Warden::Manager.after_set_user except: :fetch do |user, warden, opts|
  next unless opts[:scope] == :user && user.is_a?(User)
  record = UserSession.start!(user, request: warden.request)
  SessionTracking.store(warden, record.token)
end

Warden::Manager.after_fetch do |user, warden, opts|
  next unless opts[:scope] == :user && user.is_a?(User)
  record = UserSession.find_active_by_token(SessionTracking.token(warden))
  if record.nil? || record.user_id != user.id
    warden.raw_session.delete(SessionTracking::KEY)
    warden.logout(:user)
    throw :warden, scope: :user, message: :session_revoked
  end
  record.touch_if_stale!
  Current.user_session = record
end

Warden::Manager.before_logout do |_user, warden, opts|
  next unless opts[:scope] == :user
  token = SessionTracking.token(warden)
  UserSession.find_active_by_token(token)&.revoke! if token
end
