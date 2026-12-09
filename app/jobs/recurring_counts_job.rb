# Hourly: creates counts for every template that's due by its organization's calendar (see config/recurring.yml), so
# a count is made soon after midnight where the business is, and named for that day. Templates already run that day
# have moved on to their next date, so running again changes nothing.
class RecurringCountsJob < ApplicationJob
  queue_as :default

  def perform
    # Somewhere it's already tomorrow: the furthest any organization's calendar can be ahead of UTC.
    CountTemplate.due(Date.current + 1).includes(:organization).find_each do |template|
      in_time_zone(organization: template.organization) do
        Counts::FromTemplate.call(template) if template.next_run_on <= Date.current
      end
    rescue StandardError => e
      Rails.error.report(e, context: { count_template_id: template.id })
    end
  end
end
