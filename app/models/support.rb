# Support access with the owner's consent (ADR-029).
#
# Magpie staff (users.staff, set from the console: `bin/rails support:staff`)
# can open an organization only while an owner's grant is active and they've
# started a session with a reason; the owners are emailed each time. Inside,
# they act through a stand-in membership that isn't stored: its role is "Magpie
# support" with view-only or change permissions, never people, billing, API
# tokens or exports. What they do is recorded under their own name, and audit
# events carry the session.
module Support
  VIEW_PERMISSIONS = %w[stock.view_cost reports.view audit.view].freeze
  FULL_PERMISSIONS = (Permissions::KEYS - %w[members.manage billing.manage api.manage data.export]).freeze

  module_function

  # Staff must use two-factor sign-in to open customer organizations
  # (config.x.support_requires_two_factor; on in production).
  def two_factor_required? = Rails.configuration.x.support_requires_two_factor != false

  def eligible?(user) = user&.staff? && (!two_factor_required? || user.otp_enabled?)

  # The open session a staff member has in an organization, if its grant is still active.
  def session_for(user, organization)
    return nil unless eligible?(user) && organization
    session = SupportSession.open.joins(:grant).merge(SupportGrant.active).includes(:grant)
                            .where(organization_id: organization.id, user_id: user.id).order(started_at: :desc).first
    session if session&.active?
  end

  # A stand-in membership for an open session (read-only; never saved).
  def membership_for(user, organization)
    session = session_for(user, organization) or return nil
    role = Role.new(organization:, key: "support", name: "#{Brand.name} support", permissions: session.grant.full? ? FULL_PERMISSIONS : VIEW_PERMISSIONS)
    Membership.new(organization:, user:, role:, status: "active").tap do |membership|
      membership.support_session = session
      role.readonly!
      membership.readonly!
    end
  end

  # Starts a session and tells the owners.
  def start!(user:, organization:, reason:)
    raise Authorization::NotAuthorized, "Only #{Brand.name} staff with two-factor sign-in can do this" unless eligible?(user)
    grant = SupportGrant.current_for(organization) or raise Authorization::NotAuthorized, "This organization hasn't granted support access"
    session = SupportSession.transaction do
      SupportSession.open.where(user:, organization:).find_each(&:end!)
      grant.sessions.create!(organization:, user:, reason:, started_at: Time.current)
    end
    AuditEvent.record("support.session_started", organization:, user:, auditable: session, data: { reason:, access: grant.access })
    # Always, whatever their notification settings: this is a security notice.
    organization.owners.each do |owner|
      Notification.create!(organization:, user: owner, kind: "support_access", title: "#{Brand.name} support (#{user.name}) opened #{organization.name}",
                           body: reason, url_path: "/settings/support_access", created_at: Time.current)
      SupportMailer.with(session:, owner:).session_started.deliver_later
    end
    session
  end
end
