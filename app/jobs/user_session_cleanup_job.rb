# Deletes the record of a signed-out device (its IP address, browser and times) 30 days after it was signed out.
# Signed-in devices are listed in Your account › Security; signed-out ones aren't shown anywhere, and are kept only
# that long in case a sign-in needs looking into. Runs daily (config/recurring.yml).
class UserSessionCleanupJob < ApplicationJob
  KEEP_SIGNED_OUT = 30.days

  queue_as :default

  def perform
    UserSession.where(revoked_at: ...KEEP_SIGNED_OUT.ago).in_batches(of: 1_000).delete_all
  end
end
