# The one rule for showing a time, on every screen, in every email and in background jobs: the person's own time
# zone if they picked one in Your account, else their organization's, else UTC. Business days ("today" on the crew
# screens, what's due or late, when a schedule runs) stay on the organization's clock: that code reads
# organization.zone directly.
module DisplayZone
  module_function

  def for(user: nil, organization: nil) = user&.zone || organization&.zone || ActiveSupport::TimeZone["UTC"]

  def use(user: nil, organization: nil, &) = Time.use_zone(self.for(user:, organization:), &)
end
