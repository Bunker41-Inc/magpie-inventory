require "net/http"

# Delivers one webhook with a short timeout, signature header and retries
# (exponential backoff, 8 attempts). Endpoints that keep failing are disabled.
class WebhookDeliveryJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound
  MAX_ATTEMPTS = 8

  class DeliveryFailed < StandardError; end
  retry_on DeliveryFailed, wait: :polynomially_longer, attempts: MAX_ATTEMPTS do |job, error|
    delivery = job.arguments.first
    delivery.update!(status: "failed", last_error: error.message.first(500))
    endpoint = delivery.webhook_endpoint
    endpoint.increment!(:consecutive_failures)
    endpoint.update!(active: false) if endpoint.consecutive_failures >= 20
  end

  def perform(delivery)
    endpoint = delivery.webhook_endpoint
    return unless endpoint.active?
    uri = URI.parse(endpoint.url)
    raise DeliveryFailed, "Destination is not a public address" unless Webhooks::SafeAddress.public_host?(uri.host)

    body = delivery.payload.to_json
    request = Net::HTTP::Post.new(uri)
    request["Content-Type"] = "application/json"
    request["User-Agent"] = "#{Brand.name}-Webhooks/1.0"
    request["X-Webhook-Id"] = delivery.event_id
    request["X-Webhook-Signature"] = Webhooks::Signature.header(endpoint.secret, body)
    request.body = body

    delivery.increment!(:attempts)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 10) { |http| http.request(request) }
    delivery.update!(response_code: response.code.to_i)
    raise DeliveryFailed, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    delivery.update!(status: "delivered", delivered_at: Time.current, last_error: nil)
    endpoint.update_columns(consecutive_failures: 0)
  rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError, Net::ReadTimeout, Net::OpenTimeout => e
    delivery.update!(last_error: e.message.first(500))
    raise DeliveryFailed, e.message
  end
end
