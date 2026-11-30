# Request-scoped context. Convenience only: tenant isolation is enforced by
# scoped lookups (organization.items.find), authorization checks, and composite
# foreign keys — never by Current alone. Background jobs receive the
# organization explicitly and never read these values from the enqueuing request.
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :organization, :membership, :user_session, :api_token
  attribute :request_id, :ip_address, :user_agent, :platform

  def organization=(organization)
    super
    self.membership = nil
  end

  def request_metadata
    { request_id:, ip_address:, user_agent:, platform: }.compact
  end
end
