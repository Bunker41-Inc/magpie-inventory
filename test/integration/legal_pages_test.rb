require "test_helper"

# The Terms of Service and Privacy Policy (ADR-037): real documents, with the
# beta clause, naming the company, and quoting the deployment's own facts.
class LegalPagesTest < ActionDispatch::IntegrationTest
  teardown { %w[LEGAL_DATA_LOCATION LEGAL_PROVIDER_HOSTING LEGAL_JURISDICTION BETA_NOTICE_DAYS].each { |key| ENV.delete(key) } }

  def assert_contents_match_sections
    targets = css_select("main nav ol a").map { |link| link["href"].delete_prefix("#") }
    assert_operator targets.size, :>=, 10
    targets.each { |id| assert_select "h2[id=?]", id }
  end

  test "the terms name the company, include the beta clause, and every contents link has its section" do
    get legal_path("terms")
    assert_response :success
    assert_select "h1", "Terms of Service"
    assert_no_match(/placeholder|not legally binding/i, response.body)
    assert_match "between you and #{Brand.legal_entity}", response.body
    assert_select "h2#beta", "3. The beta"
    assert_select "#beta + p + ul li", text: /We don't charge for the Service during the beta/
    assert_select "#beta + p + ul li", text: /at least 30 days' notice by email/
    assert_select "#beta + p + ul li", text: /provided “as is” and “as available”/
    assert_select "#beta + p + ul li", text: /won't delete your organization's data/
    assert_contents_match_sections
    assert_match "the laws of Ontario, Canada", response.body
  end

  test "the terms set two ages: the age of majority to sign up or create an organization, 16 to be invited to work in one" do
    get legal_path("terms")
    assert_select "#accounts + ul li", text: /To sign up on your own or create an organization, you must be at least 18, or the age of majority where you live/
    assert_select "#accounts + ul li", text: /If an organization invites you to work in it, you must be at least 16/
    get legal_path("privacy")
    assert_select "#children + p", text: /anyone under 16/
  end

  test "the privacy policy names the company, its privacy officer, the regulator, and the deployment's facts" do
    get legal_path("privacy")
    assert_response :success
    assert_select "h1", "Privacy Policy"
    assert_no_match(/placeholder|not legally binding/i, response.body)
    assert_match "PIPEDA", response.body
    assert_select "a[href='https://www.priv.gc.ca/']"
    assert_select "#contact + p", text: /Privacy Officer, #{Regexp.escape(Brand.legal_entity)}/
    assert_match "within 30 days", response.body
    assert_match "our cloud hosting provider", response.body
    assert_match "in Canada and in other countries", response.body
    assert_contents_match_sections
  end

  test "deployment facts come from the environment" do
    ENV["LEGAL_DATA_LOCATION"] = "Canada"
    ENV["LEGAL_PROVIDER_HOSTING"] = "Example Cloud (Montréal)"
    ENV["LEGAL_JURISDICTION"] = "British Columbia"
    ENV["BETA_NOTICE_DAYS"] = "60"
    get legal_path("privacy")
    assert_match "We store the Service's data in Canada.", response.body
    assert_match "Hosting and database: Example Cloud (Montréal)", response.body
    get legal_path("terms")
    assert_match "the laws of British Columbia, Canada", response.body
    assert_match "at least 60 days' notice by email", response.body
  end

  test "sign-up links both, and the footers name the product and its maker" do
    get new_user_registration_path
    assert_select "a[href=?]", legal_path("terms"), text: "Terms"
    assert_select "a[href=?]", legal_path("privacy"), text: "Privacy Policy"
    assert_select "footer", text: /© #{Date.current.year} #{Brand.name} · A product of #{Regexp.escape(Brand.maker)}/
  end
end
