class User < ApplicationRecord
  devise :database_authenticatable, :registerable, :recoverable, :rememberable,
         :validatable, :confirmable, :lockable, :trackable, :timeoutable

  encrypts :otp_secret

  has_many :memberships, dependent: :destroy
  has_many :support_sessions, dependent: :restrict_with_error # Magpie staff visits to customer organizations (ADR-029)
  has_many :organizations, through: :memberships
  has_many :user_sessions, dependent: :delete_all
  has_many :api_tokens, dependent: :destroy
  belongs_to :last_organization, class_name: "Organization", optional: true

  # Profile photo, shown next to your name. Served to you, and to members of
  # the organizations you belong to (AttachmentsController).
  has_one_attached :avatar do |avatar|
    avatar.variant :icon, resize_to_fill: [ 128, 128 ], format: :webp, preprocessed: false
  end

  validates :name, presence: true, length: { maximum: 100 }
  validates :avatar, image: true
  validate { errors.add(:time_zone, "isn't a known time zone") if time_zone.present? && ActiveSupport::TimeZone[time_zone].nil? }

  scope :anonymized, -> { where("email LIKE 'deleted-user-%@invalid.example'") }

  def active_memberships = memberships.where(status: "active").includes(:organization, :role)

  # The active membership, or for Magpie staff with an open support session,
  # a stand-in membership (Support, ADR-029).
  def membership_for(organization)
    return nil unless organization
    memberships.find_by(organization_id: organization.id, status: "active") || (Support.membership_for(self, organization) if staff?)
  end

  def member_of?(organization) = membership_for(organization).present?

  def first_name = name.to_s.split.first

  def initials = name.to_s.split.first(2).map { |part| part[0] }.join.upcase

  def otp_enabled? = otp_enabled_at.present? && otp_secret.present?

  # The shared demo account (Demo::Account, ADR-046) is never locked by wrong passwords: its address is public, so
  # anyone could lock out everyone else, the app stores' reviewers included.
  def lock_strategy_enabled?(strategy) = !demo? && super

  # Nor are the IP addresses it signs in from kept: everyone signed in to it can see its account pages.
  def update_tracked_fields(request)
    super
    self.current_sign_in_ip = self.last_sign_in_ip = nil if demo?
  end

  def theme = preferences.fetch("theme", "system")

  # The time zone picked in Your account; nil means "use the organization's".
  def zone = time_zone.presence && ActiveSupport::TimeZone[time_zone]

  # Records that this person accepted the current Terms (Legal.updated_on), on signing up or accepting an invitation
  # with the notice above the button. Copies without the Terms and Privacy pages (Legal.pages?) have nothing to accept.
  def accept_current_terms
    return unless Legal.pages?
    self.terms_accepted_at = Time.current
    self.terms_version = Legal.updated_on.iso8601
  end

  # Accounts are anonymized rather than deleted so the inventory ledger and audit
  # trail keep a stable reference ("Deleted user"). Personal data is removed, as
  # the Privacy Policy says: name, email, password, two-step sign-in, photo and
  # the signed-in devices (with their IP addresses and browsers), now. API tokens
  # are revoked, not deleted: they're the organization's record of what had access.
  def anonymize!
    transaction do
      user_sessions.delete_all
      api_tokens.update_all(revoked_at: Time.current)
      memberships.destroy_all
      update_columns(
        email: "deleted-user-#{id}@invalid.example", name: "Deleted user", encrypted_password: "",
        unconfirmed_email: nil, otp_secret: nil, otp_enabled_at: nil, otp_backup_code_digests: [],
        current_sign_in_ip: nil, last_sign_in_ip: nil, preferences: {}, last_organization_id: nil,
        locked_at: Time.current, remember_created_at: nil, deletion_requested_at: Time.current
      )
    end
    avatar.purge if avatar.attached?
  end

  # Organizations this person is the only owner of that aren't already being deleted. Deleting the account would
  # leave each one with nobody who can manage or delete it, so it's handed over or deleted first.
  def sole_owner_organizations
    memberships.active.joins(:role).where(roles: { key: "owner" }).includes(:organization).map(&:organization).select do |org|
      org.deletion_scheduled_at.nil? && org.memberships.active.joins(:role).where(roles: { key: "owner" }).count == 1
    end
  end

  def anonymized? = email.end_with?("@invalid.example") && email.start_with?("deleted-user-")

  # Devise: block sign-in for anonymized accounts.
  def active_for_authentication? = super && !anonymized?

  # Devise: deliver mail through Active Job so requests stay fast.
  def send_devise_notification(notification, *args)
    devise_mailer.send(notification, self, *args).deliver_later
  end
end
