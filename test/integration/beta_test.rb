require "test_helper"

# The free beta (ADR-037): the label and the strip across the top, "Free during
# the beta" where people sign up, what the beta means, billing kept off, and
# who joined during it.
class BetaTest < ActionDispatch::IntegrationTest
  teardown { ENV.delete("BETA"); ENV.delete("BETA_NOTICE_DAYS"); ENV.delete("STRIPE_SECRET_KEY") }

  def beta! = ENV["BETA"] = "1"

  test "off by default: no label, no beta page, and the usual sign-up wording" do
    get root_path
    assert_select "a", text: "Beta", count: 0
    assert_select "aside[aria-label='About the beta']", count: 0
    assert_select "main li", text: "No credit card"
    assert_no_match "Free during the beta", response.body
    get "/beta"
    assert_response :not_found
    get sitemap_path
    assert_not_includes response.body, "/beta"
  end

  test "in the beta, the label opens what it means, on the public site, the sign-in pages and in the app" do
    beta!
    get root_path
    assert_select "header a[href='/beta'][aria-label='Beta: what it means']", text: "Beta"
    assert_select "main a[href='/beta']", text: /Hosted free during the beta, with every feature/m
    assert_select "section[aria-labelledby=closing-heading]", text: /Free during the beta\. No credit card\./
    get new_user_session_path
    assert_select "header a[href='/beta']", text: "Beta"
    org, user, = setup_org
    sign_in user
    get dashboard_path(script_name: "/o/#{org.slug}")
    assert_select "aside a[href='/beta']", text: "Beta"
    assert_select "a[href='/beta']", text: /About the beta/
  end

  test "in the beta, a strip across the top of every page says so and can be put away; not on /beta or the demo site" do
    beta!
    strip = "body > aside[aria-label='About the beta'][data-controller=dismissible]"
    get root_path
    assert_select strip, text: /Magpie is in beta\..*Hosting is free for now, with at least 30 days' notice/m
    assert_select "#{strip} a[href='/beta']", text: "What the beta means"
    assert_select "#{strip} button[aria-label='Hide the beta notice'][data-action='dismissible#dismiss']"
    get new_user_session_path
    assert_select strip
    org, user, = setup_org
    sign_in user
    get items_path(script_name: "/o/#{org.slug}")
    assert_select strip
    get "/beta"
    assert_select strip, count: 0
    ENV["DEMO_SITE"] = "1"
    get new_user_session_path
    assert_select strip, count: 0
  ensure
    ENV.delete("DEMO_SITE")
  end

  test "the beta page says it's free, how much notice comes before fees, and where the formal terms are" do
    beta!
    ENV["BETA_NOTICE_DAYS"] = "45"
    get "/beta"
    assert_response :success
    assert_select "h1", "What the beta means"
    assert_select "main li", text: /at least 45 days' notice/
    assert_select "main li", text: /It's for the hosted service.*free under the AGPL, beta or not/m
    assert_select "a[href=?]", legal_path("terms", anchor: "beta")
    get legal_path("terms")
    assert_select "#beta + p + ul", text: /at least 45 days' notice/
    get sitemap_path
    assert_includes response.body, beta_url
  end

  test "signing up says it's free during the beta" do
    beta!
    get new_user_registration_path
    assert_match "Free during the beta. No credit card.", response.body
    assert_select "a[href='/beta']", text: "What the beta means"
  end

  test "billing stays off during the beta even when Stripe keys are set" do
    ENV["STRIPE_SECRET_KEY"] = "rk_test_not_a_real_key"
    assert Billing.configured?
    beta!
    assert_not Billing.configured?
    org, user, = setup_org
    sign_in user
    get settings_billing_path(script_name: "/o/#{org.slug}")
    assert_match "Free during the beta, with every feature.", response.body
    post checkout_settings_billing_path(script_name: "/o/#{org.slug}"), params: { plan: "default" }
    assert_redirected_to settings_billing_path(script_name: "/o/#{org.slug}")
  end

  test "organizations made during the beta are stamped, and can be listed with their owners" do
    before, = setup_org(name: "Before Beta Co")
    assert_nil before.beta_joined_at
    beta!
    during, user, = setup_org(name: "Beta Café")
    assert_not_nil during.beta_joined_at
    rows = CSV.parse(Beta.organizations_csv, headers: true)
    assert_equal [ "Beta Café" ], rows.map { |r| r["Organization"] }
    assert_equal user.email, rows.first["Owner emails"]
    sign_in user
    get settings_billing_path(script_name: "/o/#{during.slug}")
    assert_match "Joined during the beta on", response.body
  end
end
