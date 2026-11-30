module Api
  module V1
    class MeController < BaseController
      def show
        render json: {
          user: { id: Current.user.id, name: Current.user.name, email: Current.user.email },
          organization: { id: current_organization.id, slug: current_organization.slug, name: current_organization.name,
                          currency: current_organization.currency, features: current_organization.features },
          role: current_membership.role.name, permissions: current_membership.role.permissions,
          token: { name: api_token.name, scopes: api_token.scopes, kind: api_token.kind, expires_at: api_token.expires_at }
        }
      end
    end
  end
end
