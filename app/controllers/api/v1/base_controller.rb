module Api
  module V1
    # JSON API for integrations, native apps and offline sync. Calls the same
    # domain operations as the HTML controllers — there is no separate API
    # implementation of business rules.
    #
    # Auth: `Authorization: Bearer mgp_…` (organization-scoped, revocable,
    # scoped tokens). Errors: { "error": { "code", "message", "details" } }.
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate_token!
      rate_limit to: 600, within: 1.minute, by: -> { @api_token&.id || request.remote_ip },
                 with: -> { render_error(:rate_limited, "Too many requests. Slow down and retry after a minute.", status: :too_many_requests) }
      around_action :use_time_zone

      rescue_from ActiveRecord::RecordNotFound, with: -> { render_error(:not_found, "Not found", status: :not_found) }
      rescue_from ActiveRecord::RecordInvalid, with: ->(e) { render_error(:invalid, e.record.errors.full_messages.to_sentence, status: :unprocessable_content, details: e.record.errors.to_hash) }
      rescue_from ActionController::ParameterMissing, with: ->(e) { render_error(:invalid, e.message, status: :bad_request) }
      rescue_from Authorization::NotAuthorized, with: ->(e) { render_error(:forbidden, e.message, status: :forbidden) }
      rescue_from Inventory::Ledger::IdempotencyConflict, with: ->(e) { render_error(:idempotency_conflict, e.message, status: :conflict) }
      rescue_from Inventory::Ledger::StaleQuantity, with: ->(e) { render_error(:stale_quantity, e.message, status: :conflict, details: { current_quantity: Quantity.to_api(e.current) }) }
      rescue_from Inventory::Ledger::InsufficientStock, with: ->(e) { render_error(:insufficient_stock, e.message, status: :unprocessable_content, details: { available: Quantity.to_api(e.available) }) }
      rescue_from Inventory::Ledger::Error, with: ->(e) { render_error(:invalid, e.message, status: :unprocessable_content) }
      rescue_from Counts::Conflict, with: ->(e) { render_error(:conflict, e.message, status: :conflict) }
      rescue_from Counts::Error, with: ->(e) { render_error(:invalid, e.message, status: :unprocessable_content) }

      private

      attr_reader :api_token

      def current_organization = Current.organization
      def current_membership = Current.membership

      def authenticate_token!
        token = authenticate_with_http_token { |secret, _| ApiToken.authenticate(secret) }
        return render_error(:unauthorized, "Missing, invalid, expired or revoked API token", status: :unauthorized) unless token
        @api_token = token
        Current.api_token = token
        Current.user = token.user
        Current.organization = token.organization
        Current.membership = token.membership
        Current.request_id = request.request_id
        Current.ip_address = (request.remote_ip unless token.user.demo?) # ADR-046
        Current.user_agent = request.user_agent
        Current.platform = token.platform || "api"
      end

      def require_scope!(scope)
        raise Authorization::NotAuthorized, "This token doesn't have the '#{scope}' scope" unless api_token.allows?(scope)
      end

      def authorize!(permission, location: nil)
        raise Authorization::NotAuthorized unless current_membership&.can?(permission, location:)
      end

      # Dates the API writes (a count's name) follow the same rule as the screens (DisplayZone).
      def use_time_zone(&) = DisplayZone.use(user: Current.user, organization: current_organization, &)

      def render_error(code, message, status:, details: nil)
        render json: { error: { code:, message:, details: }.compact }, status:
      end

      # Keyset pagination: ?after=<id>&limit=<n> (max 500).
      def paginate(scope)
        limit = params.fetch(:limit, 100).to_i.clamp(1, 500)
        scope = scope.where("#{scope.table_name}.id > ?", params[:after].to_i) if params[:after].present?
        records = scope.reorder(:id).limit(limit + 1).to_a
        has_more = records.size > limit
        records = records.first(limit)
        [ records, { has_more:, next_after: has_more ? records.last.id : nil } ]
      end

      def idempotency_key!
        key = request.headers["Idempotency-Key"].presence || params[:idempotency_key].presence
        raise ActionController::ParameterMissing, :idempotency_key unless key
        raise ActionController::BadRequest, "Idempotency key too long" if key.length > 100
        "api:u#{Current.user.id}:#{key}"
      end
    end
  end
end
