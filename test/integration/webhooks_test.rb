require "test_helper"

class WebhooksTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "endpoints must be public addresses (SSRF protection)" do
    %w[http://127.0.0.1/x http://localhost:3000/x http://10.0.0.5/hook http://169.254.169.254/latest/meta-data http://[::1]/x].each do |url|
      endpoint = @org.webhook_endpoints.build(url:, events: [ "stock.changed" ])
      assert_not endpoint.valid?, url
    end
    assert @org.webhook_endpoints.build(url: "https://93.184.216.34/hook", events: [ "stock.changed" ]).valid?
  end

  test "stock changes publish signed deliveries" do
    endpoint = @org.webhook_endpoints.create!(url: "https://93.184.216.34/hook", events: [ "stock.changed" ])
    loc = create_location(@org)
    item = create_item(@org)
    perform_enqueued_jobs(only: StockWebhookJob) { stock!(item, loc, 2, actor: @owner) }
    delivery = endpoint.deliveries.sole
    assert_equal "stock.changed", delivery.event
    assert_equal "2", delivery.payload.dig("data", "movements", 0, "quantity_delta")

    body = delivery.payload.to_json
    header = Webhooks::Signature.header(endpoint.secret, body, Time.at(1_700_000_000))
    t, v1 = header.split(",").map { |p| p.split("=", 2).last }
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", endpoint.secret, "#{t}.#{body}"), v1
  end

  test "API tokens are created once-visible and revocable from settings" do
    post settings_developer_tokens_path(org), params: { name: "Zapier", scopes: %w[read stock], expires_in: "90" }
    follow_redirect!
    secret = css_select(".select-all").first.text.strip
    assert secret.start_with?("mgp_")
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{secret}" }
    assert_response :success
    token = @org.api_tokens.find_by!(name: "Zapier")
    delete settings_developer_token_path(token, **org)
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{secret}" }
    assert_response :unauthorized
  end

  test "members without api.manage can't open developer settings" do
    member = create_user
    add_member(@org, member, "manager")
    sign_in member
    get settings_developers_path(org)
    assert_response :forbidden
  end

  test "API docs render" do
    get "/docs/api"
    assert_response :success
    assert_match "Idempotency-Key", response.body
  end
end
