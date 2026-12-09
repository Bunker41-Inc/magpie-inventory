class ApplicationJob < ActiveJob::Base
  # Automatically retry jobs that encountered a deadlock
  # retry_on ActiveRecord::Deadlocked

  # Most jobs are safe to ignore if the underlying records are no longer available
  # discard_on ActiveJob::DeserializationError

  private

  # Jobs run outside any request, on UTC. Anything one writes for people (a count's name, an export's dates, an
  # alert's due date) follows the same rule as the screens (DisplayZone): the person it's for, else the organization.
  def in_time_zone(organization:, user: nil, &) = DisplayZone.use(user:, organization:, &)
end
