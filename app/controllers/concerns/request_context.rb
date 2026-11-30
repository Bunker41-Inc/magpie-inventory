# Captures request metadata for audit trails and the ledger.
module RequestContext
  extend ActiveSupport::Concern

  included do
    before_action :set_request_context
  end

  private

  def set_request_context
    Current.request_id = request.request_id
    Current.ip_address = request.remote_ip
    Current.user_agent = request.user_agent
    Current.platform = hotwire_native_app? ? (request.user_agent.to_s.include?("Android") ? "android" : "ios") : "web"
  end
end
