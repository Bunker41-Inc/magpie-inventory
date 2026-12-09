# Resolves the organization from the /o/:org path segment and verifies an
# active membership on every request. Unknown org and "not a member" are
# indistinguishable (404) so slugs can't be probed.
module TenantContext
  extend ActiveSupport::Concern

  included do
    helper_method :current_organization, :current_membership, :tenant_request?, :organization_root_path
  end

  private

  def current_organization = Current.organization
  def current_membership = Current.membership
  def tenant_request? = current_organization.present?

  def organization_root_path(organization) = "#{TenantPath.prefix(organization)}/"

  def tenant_path? = request.env[TenantPath::ENV_KEY].present?

  def set_current_organization
    organization = Organization.find_by(slug: request.env[TenantPath::ENV_KEY])
    membership = organization && current_user && current_user.membership_for(organization)
    raise ActiveRecord::RecordNotFound, "Organization not found" unless membership

    Current.organization = organization
    Current.membership = membership
    remember_organization(organization, membership)
  end

  def remember_organization(organization, membership)
    return if membership.support? # Magpie support: nothing is written to the customer's records (ADR-029)
    current_user.update_column(:last_organization_id, organization.id) if current_user.last_organization_id != organization.id
    membership.update_column(:last_active_at, Time.current) if membership.last_active_at.nil? || membership.last_active_at < 10.minutes.ago
  end

  # Times on screen follow DisplayZone: the person's own zone, else the organization's, else UTC. Declared in
  # ApplicationController after set_current_organization: before it, there's no organization to fall back on.
  def use_time_zone(&) = DisplayZone.use(user: current_user, organization: Current.organization, &)

  # URL options for linking into another organization (or from outside one).
  def organization_url_options(organization) = { script_name: TenantPath.prefix(organization) }
end
