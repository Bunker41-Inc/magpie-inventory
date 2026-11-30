module Webhooks
  # Blocks deliveries to private, loopback, link-local and metadata addresses
  # (SSRF protection). Checked when saving the endpoint and again at delivery
  # time against the resolved IPs (DNS can change).
  module SafeAddress
    BLOCKED = %w[0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24 192.168.0.0/16
                 198.18.0.0/15 224.0.0.0/4 240.0.0.0/4 ::1/128 fc00::/7 fe80::/10 ::ffff:0:0/96].map { |c| IPAddr.new(c) }.freeze

    module_function

    def public_host?(host)
      return true if Rails.env.local? && ENV["WEBHOOKS_ALLOW_PRIVATE"] == "1"
      addresses = resolve(host)
      addresses.any? && addresses.none? { |ip| BLOCKED.any? { |range| range.include?(ip) } }
    end

    def resolve(host)
      ip = IPAddr.new(host) rescue nil
      return [ ip ] if ip
      Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map { |a| IPAddr.new(a.ip_address) }.uniq
    rescue SocketError, IPAddr::InvalidAddressError
      []
    end
  end

  # Signature header: "t=<unix>,v1=<hex HMAC-SHA256 of "<t>.<body>">".
  # Receivers should reject timestamps older than 5 minutes (replays).
  module Signature
    module_function

    def header(secret, body, time = Time.current)
      t = time.to_i
      "t=#{t},v1=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{t}.#{body}")}"
    end
  end

  module_function

  # Queues a delivery for every active endpoint subscribed to the event.
  def publish(organization, event, data)
    WebhookEndpoint.where(organization:).for_event(event).find_each do |endpoint|
      delivery = endpoint.deliveries.create!(organization:, event:, event_id: "evt_#{SecureRandom.hex(12)}",
                                             payload: { id: nil, type: event, created_at: Time.current.iso8601, organization: organization.slug, data: })
      delivery.update_columns(payload: delivery.payload.merge("id" => delivery.event_id))
      WebhookDeliveryJob.perform_later(delivery)
    end
  end
end
