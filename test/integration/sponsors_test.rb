require "test_helper"

# The founding sponsorship program (ADR-097): the page, its inquiry form (emailed to the support address, with its
# spam checks), where it's linked from, and the list of sponsors, which stays empty until one signs.
class SponsorsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  ANSWERS = { name: "Avery Chen", organization: "Northwind Scanners", email: "avery@northwind.example", job_title: "Partnerships",
              website: "northwind.example", level: "technology", interests: %w[hardware integration], message: "We'd like to talk about handhelds." }.freeze

  teardown { ENV.delete("PUBLIC_SITE") }

  test "the page says what Magpie is, why it matters, the four yearly levels in Canadian dollars, and how to start" do
    get sponsors_path
    assert_response :success
    assert_select "title", "Sponsor open source inventory software · #{Brand.name}"
    assert_operator css_select("meta[name=description]").first["content"].length, :<=, 170
    assert_select "h1", "Help us make professional inventory technology accessible to everyone"
    assert_select "main a[href='#inquiry']", text: "Become a founding sponsor"
    assert_select "main a[href=?]", Brand.source_url, text: /Explore the open source project/
    assert_select "#glance-heading + dl", text: /GNU AGPL.*iPhone, iPad and Android.*Bunker41 Inc\./m
    assert_select "#why-heading", "Professional tools shouldn't be a privilege reserved for businesses with large budgets."

    Sponsorship::CAPABILITIES.each { |capability| assert_select "#ecosystem h3", text: capability.name }
    { "community" => "$1,000", "supporting" => "$5,000", "technology" => "$10,000", "patron" => "$25,000" }.each do |key, amount|
      tier = Sponsorship.tier(key)
      assert_select "#tiers li", text: /#{Regexp.escape(tier.name)}.*#{Regexp.escape(amount)}\s*CAD a year/m
      assert_select "#tiers a[href=?]", sponsors_path(level: key, anchor: "inquiry"), text: /Ask about this level: #{tier.name}/
    end
    assert_select "#tiers li", text: /Everything in Technology Partner/
    assert_select "#tiers", text: /doesn.t provide equity, ownership, exclusivity or control/
    assert_select "#tiers a[href=?]", sponsors_path(level: "custom", anchor: "inquiry")
    assert_select "#supports li", Sponsorship::SUPPORTS.size
    assert_select "#roadmap .badge-accent", text: "Groundwork in place"
    assert_select "#commitment", text: /administered by Bunker41 Inc\..*isn't a charitable donation/m

    faq = css_select("script[type='application/ld+json']").map { |s| JSON.parse(s.text) }.find { |b| b["@type"] == "FAQPage" }
    assert_equal Sponsorship.faq.map(&:first), faq["mainEntity"].pluck("name")
    assert_select "#questions summary", 10
    assert_select "main a[href='#inquiry']", text: "Let's talk about sponsorship"
    assert_not_includes response.body, "tax-deductible"
    assert_select "#sponsors", 0, "no sponsors are shown until one has signed"
  end

  test "the form asks for what's needed, says what's optional, and can start at a level" do
    get sponsors_path(level: "patron")
    assert_select "form#inquiry-form[action=?][method=post]", sponsors_path(anchor: "inquiry") do
      assert_select "input#sponsorship_inquiry_name[required][autocomplete=name]"
      assert_select "input#sponsorship_inquiry_organization[required][autocomplete=organization]"
      assert_select "input#sponsorship_inquiry_email[type=email][required][autocomplete=email]"
      assert_select "input#sponsorship_inquiry_job_title[autocomplete=organization-title]:not([required])"
      assert_select "input#sponsorship_inquiry_website[autocomplete=url]:not([required])"
      assert_select "select#sponsorship_inquiry_level[required] option[selected][value=patron]"
      assert_select "fieldset legend", /Partnership or integration interests/
      Sponsorship::INTERESTS.each_key { |key| assert_select "input[type=checkbox][name='sponsorship_inquiry[interests][]'][value=?]", key }
      assert_select "textarea#sponsorship_inquiry_message"
      assert_select "[aria-hidden=true] input[name='sponsorship_inquiry[fax_number]'][tabindex='-1'][autocomplete=off]"
      assert_select "input[type=hidden][name=form_token]"
    end
    get sponsors_path(level: "everything")
    assert_select "select#sponsorship_inquiry_level option[selected]", 0
  end

  test "an inquiry is emailed to the support address, replying goes to the person who sent it, and the next page says what's next" do
    assert_enqueued_emails(1) { send_inquiry }
    assert_redirected_to sponsors_thanks_path
    follow_redirect!
    assert_select "h1", "Thank you. Your inquiry has been sent."
    assert_select "meta[name=robots][content=noindex]"

    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ Brand.support_email ], mail.to
    assert_equal [ "avery@northwind.example" ], mail.reply_to
    assert_equal "Sponsorship inquiry from Northwind Scanners: Technology Partner", mail.subject
    text = mail.text_part.body.to_s
    [ "Avery Chen <avery@northwind.example>", "Job title: Partnerships", "Website: https://northwind.example",
      "Level: Technology Partner", "Interested in: Hardware or equipment for testing and Working together on an integration",
      "We'd like to talk about handhelds." ].each { |line| assert_includes text, line }
    assert_includes mail.html_part.body.to_s, "Northwind Scanners"
  end

  test "what's missing or wrong is listed at the top, linked to each field and said beside it, and nothing is sent" do
    assert_no_enqueued_emails do
      send_inquiry(name: "", organization: "  ", email: "avery at northwind", website: "not a site", level: "")
    end
    assert_response :unprocessable_content
    assert_select "#inquiry-errors[role=alert][tabindex='-1'][autofocus]" do
      %w[name organization email website level].each { |field| assert_select "a[href='#sponsorship_inquiry_#{field}']" }
    end
    assert_select "input#sponsorship_inquiry_name[aria-invalid=true][aria-describedby=sponsorship_inquiry_name_error]"
    assert_select "#sponsorship_inquiry_name_error", "Your name can't be blank"
    assert_select "#sponsorship_inquiry_email_error", "Work email doesn't look like an email address"
    assert_select "input#sponsorship_inquiry_email[aria-describedby='sponsorship_inquiry_email_error inquiry-email-hint']"
    assert_select "#sponsorship_inquiry_website_error", /isn't a web address/
    assert_select "input#sponsorship_inquiry_website[value='not a site']", 1, "a wrong address is shown as it was typed"
    assert_select "input#sponsorship_inquiry_job_title[value=Partnerships]:not([aria-invalid])", 1, "what was right is kept"
    assert_select "input[type=checkbox][value=hardware][checked]"
  end

  test "bots: the field people can't see filled in, or a form sent sooner than a person could, look sent but aren't" do
    assert_no_enqueued_emails { send_inquiry(fax_number: "555-0100") }
    assert_redirected_to sponsors_thanks_path

    get sponsors_path
    assert_no_enqueued_emails { post sponsors_path, params: { sponsorship_inquiry: ANSWERS, form_token: form_token } }
    assert_redirected_to sponsors_thanks_path
  end

  test "a form open for over a day, or with no time on it, is shown again to check and then sends straight away" do
    get sponsors_path
    token = form_token
    travel 2.days
    assert_no_enqueued_emails { post sponsors_path, params: { sponsorship_inquiry: ANSWERS, form_token: token } }
    assert_response :unprocessable_content
    assert_select "#inquiry-errors", /open for over a day/
    assert_select "input#sponsorship_inquiry_organization[value='Northwind Scanners']"
    assert_enqueued_emails(1) { post sponsors_path, params: { sponsorship_inquiry: ANSWERS, form_token: form_token } }
    assert_redirected_to sponsors_thanks_path

    assert_no_enqueued_emails { post sponsors_path, params: { sponsorship_inquiry: ANSWERS } }
    assert_response :unprocessable_content
  end

  test "line breaks typed into a name or organization don't reach the email's headers" do
    send_inquiry(name: "Avery\r\nBcc: someone@example.com", organization: "Northwind\nScanners")
    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.last
    assert_equal "Sponsorship inquiry from Northwind Scanners: Technology Partner", mail.subject
    assert_empty Array(mail.bcc)
    assert_equal [ Brand.support_email ], mail.to
  end

  test "only on the public site" do
    ENV["PUBLIC_SITE"] = "0"
    get "/sponsors"
    assert_response :not_found
    post "/sponsors", params: { sponsorship_inquiry: ANSWERS }
    assert_response :not_found
  end

  test "linked from the menu, the footer, the home page, the sitemap, llms.txt, the README and GitHub's Sponsor button" do
    get root_path
    assert_select "header nav[aria-label=Main] a[href=?]", sponsors_path, text: "Sponsors"
    assert_select "header details a[href=?]", sponsors_path, text: "Sponsors"
    assert_select "footer a[href=?]", sponsors_path, text: "Become a sponsor"
    assert_select "main a[href=?]", sponsors_path, text: "Become a founding sponsor"
    get sitemap_path
    assert_includes response.body, "<loc>#{sponsors_url}</loc>"
    assert_not_includes response.body, sponsors_thanks_url
    get llms_path
    assert_includes response.body, "(#{sponsors_url})"
    assert_includes Rails.root.join("README.md").read, "https://magpieinventory.com/sponsors"
    assert_equal [ "https://magpieinventory.com/sponsors" ], YAML.load_file(Rails.root.join(".github/FUNDING.yml"))["custom"]
  end

  test "signed sponsors are listed by level, highest first, with sponsored links; the list in the repository has only real entries" do
    Tempfile.create([ "sponsors", ".yml" ]) do |file|
      file.write({ "sponsors" => [
        { "name" => "Example Supporter", "tier" => "community", "since" => Date.new(2027, 1, 2) },
        { "name" => "Example Patron", "tier" => "patron", "url" => "https://patron.example", "since" => Date.new(2027, 2, 1) }
      ] }.to_yaml)
      file.flush
      sponsors = Sponsorship.sponsors(file.path)
      assert_equal [ "Example Patron", "Example Supporter" ], sponsors.map(&:name)

      html = Nokogiri::HTML5.fragment(ApplicationController.render(partial: "sponsors/wall", locals: { sponsors: }))
      assert_equal [ "Founding Patrons", "Community Sponsors" ], html.css("h3").map(&:text)
      link = html.at_css("[data-sponsor='Example Patron'] a")
      assert_equal "https://patron.example", link["href"]
      assert_equal "sponsored noopener", link["rel"]
      assert_nil html.at_css("[data-sponsor='Example Supporter'] a")
    end

    Sponsorship.sponsors.each do |sponsor|
      assert Sponsorship.tier(sponsor.tier), "#{sponsor.name}: #{sponsor.tier} isn't a level"
      assert sponsor.url.nil? || sponsor.url.start_with?("https://"), "#{sponsor.name}: links are https"
      assert sponsor.logo.nil? || Rails.root.join("app/assets/images", sponsor.logo).exist?, "#{sponsor.name}: #{sponsor.logo} is missing"
      assert sponsor.since, "#{sponsor.name}: when the agreement started"
    end
  end

  private

  def send_inquiry(**changes)
    get sponsors_path
    token = form_token
    travel SponsorsController::MIN_SECONDS.seconds + 1
    post sponsors_path, params: { sponsorship_inquiry: ANSWERS.merge(changes), form_token: token }
  end

  def form_token = css_select("input[name=form_token]").first["value"]
end
