class ImportJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound
  # Safe to retry: completed groups (or sales lines) are skipped and stock posts are idempotent.
  retry_on ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout, wait: 5.seconds, attempts: 3

  def perform(import)
    return if import.finished?
    in_time_zone(organization: import.organization, user: import.user) do
      import.sales? ? Imports::Sales::Apply.call(import) : Imports::Run.call(import)
    end
  end
end
