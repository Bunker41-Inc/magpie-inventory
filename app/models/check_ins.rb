# Emails that help a new organization get going, and nudges about invitations (ADR-098). Only where the hosted
# service turns them on (CHECK_IN_EMAILS=1): a copy on your own server never sends them.
#
# In an organization's first month, to its owners (an import's to whoever started it), the most useful first:
#   import       an items import that stopped, or was left before the last step, a day ago
#   items        nothing in it after 2 days
#   first_count  items, but no count started after 7 days
#   quiet        nothing set up, and nobody back for 7 days: the last one
# Each goes once to each person, no more than one a week, at 10 in the morning where they are, and not once the thing
# is done. Invitations: one reminder to the person invited after 3 days, and a note to whoever sent it when it
# expires. Anyone can turn these off (Notification settings, or the link in each email); account and security
# emails, alerts and digests are separate.
module CheckIns
  module_function

  KINDS = %w[import items first_count quiet].freeze
  FIRST_MONTH = 30.days
  # "No more than one a week", a little under so the next one can go at the same hour a week later.
  GAP = 6.days + 12.hours
  SEND_HOUR = 10
  REMIND_INVITATION_AFTER = 3.days
  # Invitations that expired longer ago than this aren't told about: there's nothing useful to say by then.
  TELL_EXPIRED_WITHIN = 3.days

  def enabled? = ENV["CHECK_IN_EMAILS"] == "1"

  # Who signs them: a person's name reads better than a company's (CHECK_IN_SIGNATURE).
  def signature = ENV["CHECK_IN_SIGNATURE"].presence || "The #{Brand.name} team"

  # Shown at the foot of each one with the company's name (BRAND_MAILING_ADDRESS).
  def mailing_address = ENV["BRAND_MAILING_ADDRESS"].presence

  def wanted_by?(user) = user.preferences["check_ins"] != false
  def choose!(user, on) = user.update!(preferences: user.preferences.merge("check_ins" => on))

  # People these can go to at all: a confirmed address, a real account, and not the team's own.
  def reachable?(user)
    user.confirmed? && !user.demo? && !user.staff? && user.deletion_requested_at.nil? && !user.anonymized?
  end

  def send_hour?(now, user: nil, organization: nil)
    now.in_time_zone(DisplayZone.for(user:, organization:)).hour == SEND_HOUR
  end

  # When anyone in the organization last opened it. Sign-ins alone miss people who stay signed in, so the devices
  # they use say too.
  def last_seen(organization)
    members = organization.memberships.active.select(:user_id)
    [ UserSession.where(user_id: members).maximum(:last_seen_at), User.where(id: members).maximum(:current_sign_in_at) ].compact.max
  end

  # The link to turn them off works without signing in, for as long as the account exists.
  def off_token(user) = verifier.generate(user.id, purpose: :check_ins)
  def user_for(token) = (id = verifier.verified(token.to_s, purpose: :check_ins)) && User.find_by(id:)
  # URL-safe, as it's part of the link's path.
  def verifier
    @verifier ||= ActiveSupport::MessageVerifier.new(Rails.application.key_generator.generate_key("check_in_emails"), url_safe: true)
  end
end
