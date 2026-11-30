# Email summaries for people who chose a digest instead of emails as things
# happen: daily, weekly (Mondays) or monthly (the 1st), by the organization's
# own calendar. Each summary covers unread notifications not emailed yet from
# its period, of the kinds they chose Email for, so nobody gets the same
# notification twice.
class NotificationDigestJob < ApplicationJob
  queue_as :default

  PERIODS = { "daily" => 1.day, "weekly" => 1.week, "monthly" => 1.month }.freeze

  def self.due?(frequency, organization, now = Time.current)
    today = now.in_time_zone(organization.zone).to_date
    case frequency
    when "daily" then true
    when "weekly" then today.monday?
    when "monthly" then today.day == 1
    else false
    end
  end

  def perform
    Membership.active.includes(:user, :organization).where("notification_preferences->>'email_frequency' IN (?)", PERIODS.keys).find_each do |membership|
      frequency = membership.notification_preferences["email_frequency"]
      next unless self.class.due?(frequency, membership.organization)
      # Only the kinds this person gets by email: an In app or Push tick alone never becomes an email.
      notifications = Notification.where(organization: membership.organization, user: membership.user, emailed_at: nil, read_at: nil)
                                  .where("created_at > ?", PERIODS.fetch(frequency).ago).order(:created_at)
                                  .select { |n| membership.notification_channel?(n.kind, "email") }
      next if notifications.empty?
      NotificationMailer.with(user: membership.user, organization: membership.organization, notifications:, frequency:).digest.deliver_later
      Notification.where(id: notifications.map(&:id)).update_all(emailed_at: Time.current)
    end
  end
end
