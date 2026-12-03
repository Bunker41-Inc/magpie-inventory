module Settings
  # API tokens and outgoing webhooks.
  class DevelopersController < BaseController
    not_in_demo :create_token, :create_endpoint, :revoke_token, :destroy_endpoint # ADR-035: shared logins; revoking would sign others' apps out
    before_action -> { authorize!("api.manage") }

    def show
      @tokens = current_organization.api_tokens.where(kind: %w[personal integration]).includes(:user).order(created_at: :desc)
      @devices = current_organization.api_tokens.where(kind: "device").active.includes(:user).order(last_used_at: :desc)
      @endpoints = current_organization.webhook_endpoints.order(:created_at)
      @deliveries = WebhookDelivery.where(organization: current_organization).recent.limit(20).includes(:webhook_endpoint)
      @new_token = flash[:new_token]
    end

    def create_token
      scopes = Array(params[:scopes]) & ApiToken::SCOPES.keys
      expires = params[:expires_in].presence_in(%w[30 90 365]) ? params[:expires_in].to_i.days.from_now : nil
      token = ApiToken.issue!(organization: current_organization, user: current_user, name: params[:name].presence || "API token",
                              scopes:, kind: "integration", expires_at: expires)
      AuditEvent.record("api_token.created", auditable: token, data: { scopes: })
      flash[:new_token] = token.token
      redirect_to settings_developers_path, status: :see_other
    rescue ActiveRecord::RecordInvalid => e
      redirect_to settings_developers_path, alert: e.record.errors.full_messages.to_sentence, status: :see_other
    end

    def revoke_token
      token = current_organization.api_tokens.find(params[:id])
      token.revoke!
      AuditEvent.record("api_token.revoked", auditable: token)
      redirect_to settings_developers_path, notice: "Revoked. It stops working immediately.", status: :see_other
    end

    def create_endpoint
      endpoint = current_organization.webhook_endpoints.build(url: params[:url], events: Array(params[:events]), created_by: current_user)
      if endpoint.save
        AuditEvent.record("webhook.created", auditable: endpoint, data: { url: endpoint.url })
        redirect_to settings_developers_path, notice: "Webhook added. Signing secret: #{endpoint.secret}", status: :see_other
      else
        redirect_to settings_developers_path, alert: endpoint.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy_endpoint
      current_organization.webhook_endpoints.find(params[:id]).destroy!
      redirect_to settings_developers_path, notice: "Webhook removed.", status: :see_other
    end
  end
end
