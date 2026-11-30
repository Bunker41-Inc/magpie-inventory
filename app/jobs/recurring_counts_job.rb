# Daily: creates counts for every due template (see config/recurring.yml).
class RecurringCountsJob < ApplicationJob
  queue_as :default

  def perform
    CountTemplate.due.includes(:organization).find_each do |template|
      Counts::FromTemplate.call(template)
    rescue StandardError => e
      Rails.error.report(e, context: { count_template_id: template.id })
    end
  end
end
