require "test_helper"

class SecurityHeadersTest < ActionDispatch::IntegrationTest
  test "pages send a strict content security policy and permissions policy" do
    get new_user_session_path
    csp = response.headers["Content-Security-Policy"]
    assert_match "default-src 'self'", csp
    assert_match "frame-ancestors 'none'", csp
    assert_match "object-src 'none'", csp
    assert_match(/script-src 'self' 'nonce-/, csp)
    assert_no_match(/script-src[^;]*unsafe-inline/, csp)
    assert_match "camera=(self)", response.headers["Permissions-Policy"]
    assert_equal "nosniff", response.headers["X-Content-Type-Options"]
  end

  test "no inline event handlers in rendered pages" do
    org, user, = setup_org
    item = create_item(org)
    sign_in user
    [ "/o/#{org.slug}/", "/o/#{org.slug}/items", "/o/#{org.slug}/items/#{item.id}", "/o/#{org.slug}/counts/new", "/help" ].each do |path|
      get path
      assert_no_match(/\son(click|change|load|submit|error)=/i, response.body, path)
    end
  end

  test "sensitive parameters are filtered from logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter("password" => "x", "otp_secret" => "y", "token" => "z", "authorization" => "Bearer a")
    assert(filtered.values.all? { |v| v == "[FILTERED]" })
  end
end

class ActionCableMountTest < ActionDispatch::IntegrationTest
  test "Action Cable is mounted so live updates work" do
    mounted = Rails.application.routes.routes.any? { |r| r.app.respond_to?(:app) && r.app.app == ActionCable.server && r.path.spec.to_s.start_with?("/cable") }
    assert mounted, "ActionCable.server must be mounted at /cable"
  end
end
