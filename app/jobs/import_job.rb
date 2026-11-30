class ImportJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound
  # Safe to retry: completed groups are skipped and stock posts are idempotent.
  retry_on ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout, wait: 5.seconds, attempts: 3

  def perform(import)
    return if import.finished?
    Imports::Run.call(import)
  end
end
