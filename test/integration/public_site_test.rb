require "test_helper"

# The public site (ADR-036): the home page and a page for each kind of
# business, with real screenshots, signing up as that business type, the demo
# links, the sitemap and robots.txt.
class PublicSiteTest < ActionDispatch::IntegrationTest
  teardown { ENV.delete("DEMO_SITE_URL") }

  test "the home page leads with what it does and links every kind of business" do
    get root_path
    assert_response :success
    assert_select "h1", /Know what you have at every site/
    Marketing::INDUSTRIES.each { |industry| assert_select "main a[href=?]", industry_page_path(industry.slug), text: /#{Regexp.escape(industry.name)}/ }
    assert_select "#features h3", Marketing::FEATURES.size
    assert_select "a[href=?]", new_user_registration_path, text: "Start free"
    assert_select "meta[name=description]"
  end

  test "the App Store and Google Play badges: under the home page's buttons, on the counting app page and in every footer" do
    [ root_path, count_app_path, features_path ].each do |path|
      get path
      assert_select "a.store-badge[href=?] img[src*='stores/app-store'][alt=?]", Marketing::APP_STORE_URL, "Download on the App Store"
      assert_select "a.store-badge[href=?] img[src*='stores/google-play'][alt=?]", Marketing::PLAY_STORE_URL, "Get it on Google Play"
      assert_select "footer a.store-badge", 2
    end
    get root_path
    assert_select "main a.store-badge", 2
    get count_app_path
    assert_select "main a.store-badge", 2
  end

  test "the Android app is on Google Play, wherever the site says where to get the apps" do
    assert_match "Google Play for Android", Marketing.faq.to_h.fetch("Is there an app to download?")
    apps = Marketing::COMPARISON.to_h.fetch("Platform").find { |row, *| row == "Apps in the App Store and Google Play" }
    assert_equal :yes, apps[1].first
    Marketing::COMPETITORS.each { |competitor| assert_no_match(/Android/, competitor.ahead) }
    get help_article_path("devices")
    assert_select "a[href=?]", Marketing::PLAY_STORE_URL, text: "Google Play"
    assert_select "a[href=?]", Marketing::APP_STORE_URL, text: "App Store"
    assert_no_match(/isn't on Google Play/, response.body)
  end

  test "each business's page has its own screenshots and signs up as that business type" do
    Marketing::INDUSTRIES.each do |industry|
      get industry_page_path(industry.slug)
      assert_response :success, industry.slug
      assert_select "h1", industry.headline
      industry.sections.each { |section| assert_select "img[src*='marketing/#{section.shot.name}'][alt=?]", section.shot.alt }
      assert_select "a[href=?]", new_user_registration_path(use_case: industry.use_case), minimum: 1
    end
  end

  test "the features page lists every area, linked from the menu and the home page" do
    get features_path
    assert_response :success
    Marketing::FEATURE_GROUPS.each do |name, _, items|
      assert_select "section##{name.parameterize} h2", text: name
      assert_select "section##{name.parameterize} dt", items.size
    end
    get root_path
    assert_select "header a[href=?]", features_path
    assert_select "main a[href=?]", features_path, text: "See every feature"
  end

  test "the comparison shows every row for all three, says where the others are ahead, and how it was put together" do
    get compare_path
    assert_response :success
    rows = Marketing::COMPARISON.sum { |_, r| r.size }
    assert_select "tbody tr", rows
    assert_select "tbody td", rows * 3
    assert_select "caption", text: "Where they're ahead"
    assert_select "section[aria-labelledby=sources-heading]", text: /November 11, 2026.*November 23, 2026/m
    assert_select "a[href='https://www.sortly.com/'][rel~=nofollow]"
    assert_select "a[href=?]", help_article_path("moving-from-trakr")
    assert_select "section[aria-labelledby=sources-heading]", text: /isn't affiliated with either/
  end

  test "every comparison answer is one of the four kinds, and only qualified answers need a note" do
    Marketing::COMPARISON.each do |_, rows|
      rows.each do |feature, *cells|
        assert_equal 3, cells.size, feature
        cells.each do |state, note|
          assert_includes %i[yes no partial unknown], state, feature
          assert note.present?, "#{feature}: a partial answer says what's partial" if state == :partial
          assert_nil note, "#{feature}: unknown means not in their docs, nothing more" if state == :unknown
        end
      end
    end
  end

  test "the signed-out footers say whose product it is, linked, and where the source code is" do
    [ root_path, new_user_session_path ].each do |path|
      get path
      assert_select "footer a[href='https://bunker41.ca']", text: "Bunker41 Inc."
      assert_select "footer", text: /A product of Bunker41 Inc\./
      assert_select "footer a[href=?]", "https://github.com/Bunker41-Inc/magpie-inventory/tree/v#{Changelog.version}", text: "Source code"
    end
    get help_path
    assert_select "main a[href=?]", "https://github.com/Bunker41-Inc/magpie-inventory/tree/v#{Changelog.version}", text: "Source code"
  end

  test "the site says it's open source: a security point, a question, a comparison row and the Terms" do
    get root_path
    assert_select "section[aria-labelledby=trust-heading] h3", text: "Open source"
    assert_select "a[href=?]", Brand.source_url, text: /Read the source code/
    assert_select "summary", text: /Can I run it on my own server\?/
    get compare_path
    assert_select "tbody th", text: "Open source"
    assert_select "section[aria-labelledby=sources-heading]", text: /open source row is from their terms of service, read on November 30, 2026/
    get legal_path("terms")
    assert_match "GNU Affero General Public License, version 3", response.body
    assert_select "#ownership ~ p a[href=?]", Brand.source_url, text: "source code"
    assert_no_match(/reverse engineer|build a competing product/, response.body)
  end

  test "open source inventory software compared: what each is for, four kinds of answer, and every page it came from" do
    get open_source_compared_path
    assert_response :success
    assert_select "title", "Open source inventory software compared · #{Brand.name}"
    names = [ Brand.name, *Marketing::OPEN_SOURCE_PROJECTS.map(&:name) ]
    names.each { |name| assert_select "#fits-heading ~ ul h3", name }
    Marketing::OPEN_SOURCE_COMPARISON.each do |group, rows|
      assert_select "table caption", group
      rows.each do |feature, *cells|
        assert_equal names.size, cells.size, feature
        cells.each { |state, _| assert_includes %i[yes partial no unknown], state, feature }
        assert_select "tbody th", feature
      end
    end
    names.each { |name| assert_select "thead th", name }
    assert_select "section[aria-labelledby=sources-heading]", text: /read on #{Marketing::OPEN_SOURCE_COMPARED_ON}/
    Marketing::OPEN_SOURCE_PROJECTS.flat_map { |project| [ project.site, *project.sources ] }.each { |url| assert_select "a[href=?][rel~=nofollow]", url }
    get open_source_path
    assert_select "main a[href=?]", open_source_compared_path
    get root_path
    assert_select "footer a[href=?]", open_source_compared_path
    get sitemap_path
    assert_includes response.body, "<loc>#{open_source_compared_url}</loc>"
    get llms_path
    assert_includes response.body, "(#{open_source_compared_url})"
  end

  test "the open source page says what it means, both ways to use it and the licence, linked from everywhere" do
    get open_source_path
    assert_response :success
    assert_select "title", "Self-hosted, open source inventory system · #{Brand.name}"
    assert_select "h1", "Open source inventory software you can read, run and keep"
    assert_select "main p.lede", text: /is an open source inventory management system/
    Marketing.open_source_faq.each { |question, _| assert_select "summary", question }
    faq_page = css_select("script[type='application/ld+json']").flat_map { |script| JSON.parse(script.text).then { |data| data["@graph"] || [ data ] } }.find { |node| node["@type"] == "FAQPage" }
    assert_equal Marketing.open_source_faq.map(&:first), faq_page["mainEntity"].map { |q| q["name"] }
    assert_select "a[href=?]", Brand.source_url, minimum: 1
    assert_select "#your-own pre", text: /self-hosting\/install\.sh/
    assert_select "a[href=?]", "#{Brand.source_url}/blob/main/docs/SELF_HOSTING.md"
    assert_select "a[href=?]", "#{Brand.source_url}/blob/main/LICENSE", text: /Read the licence/
    assert_match '"@type":"SoftwareSourceCode"', response.body
    get root_path
    assert_select "header a.badge-neutral[href=?][aria-label=?]", open_source_path, "Open source: what it means", text: /Open source/
    assert_select "main a[href=?]", open_source_path, text: /Free to run on your own server/
    assert_select "header nav a[href=?]", open_source_path, count: 0, message: "for the curious, not in the buyers' menu (ADR-062)"
    assert_select "footer a[href=?]", open_source_path
    assert_select "section[aria-labelledby=open-source-heading] a[href=?]", open_source_path
    get sitemap_path
    assert_includes response.body, open_source_url
  end

  test "a changed copy points the source code links at its own repository" do
    ENV["SOURCE_CODE_URL"] = "https://git.example.com/inventory"
    [ new_user_session_path, help_path ].each do |path|
      get path
      assert_select "a[href='https://git.example.com/inventory']", { text: "Source code" }, path
    end
  ensure
    ENV.delete("SOURCE_CODE_URL")
  end

  test "every screenshot the site uses exists, with a dark capture for visitors in dark mode" do
    shots = Marketing::INDUSTRIES.flat_map(&:sections).map(&:shot) + Marketing::FEATURES.flat_map { |f| [ f.shot, f.phone ] }.compact +
            Marketing::CREW.map(&:last)
    names = shots.map(&:name) + %w[dashboard count-phone]
    names.uniq.each do |name|
      assert Rails.root.join("app/assets/images/marketing/#{name}.webp").exist?, "#{name}.webp is missing"
      assert Rails.root.join("app/assets/images/marketing/#{name}-dark.webp").exist?, "#{name}-dark.webp is missing (THEME=dark ruby script/marketing_screenshots.rb)"
    end
    get root_path
    assert_select "picture source[media='(prefers-color-scheme: dark)'][srcset*='marketing/dashboard-dark']"
  end

  test "the product tour is tabs over real screens, and every panel reads without the script" do
    get root_path
    assert_select "#features [role=tablist][hidden]" do
      assert_select "[role=tab]", Marketing::FEATURES.size
      assert_select "[role=tab][aria-selected=true]", 1
    end
    Marketing::FEATURES.each_with_index do |item, i|
      assert_select "[role=tabpanel]#tour-panel-#{i}[aria-labelledby=tour-tab-#{i}]:not([hidden])" do
        assert_select "h3", item.title
        assert_select "img[alt=?]", item.shot.alt
        assert_select "a[href=?]", features_path(anchor: item.anchor)
      end
    end
    get features_path
    Marketing::FEATURES.map(&:anchor).uniq.each { |anchor| assert_select "section##{anchor}" }
  end

  test "the home page answers questions, and tells search engines what it is" do
    get root_path
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    faq = data["@graph"].find { |node| node["@type"] == "FAQPage" }
    assert_equal Marketing.faq.map(&:first), faq["mainEntity"].map { |q| q["name"] }
    assert_includes data["@graph"].pluck("@type"), "SoftwareApplication"
    assert_select "details summary", text: /Do I need a barcode scanner\?/
    assert_select "details summary", text: /How much does it cost/, count: 0
    assert_select "meta[name='twitter:card'][content=summary_large_image]"

    ENV["BETA"] = "1"
    get root_path
    assert_select "details summary", text: /How much does it cost/
    assert_select "section[aria-labelledby=beta-heading]", text: /30 days' notice/
  ensure
    ENV.delete("BETA")
  end

  test "each business's page shows what that business type starts with" do
    Marketing::INDUSTRIES.each do |industry|
      preset = Organizations::Presets.fetch(industry.use_case)
      get industry_page_path(industry.slug)
      assert_select "section[aria-labelledby=preset-heading]" do
        assert_select "h2", text: /#{Regexp.escape(preset.label)}/
        place_names(preset.places).each { |name| assert_select "li", text: /#{Regexp.escape(name)}/ }
        preset.categories.each { |category| assert_select "li", text: category }
        assert_select "h3", text: /#{Regexp.escape(preset.crew_name)}/
        # Tool check-outs are a module: only listed where a new organization of that type starts with it on.
        tools = preset.starter_features.include?("checkouts") ? 0 : (preset.crew_jobs & %w[checkout checkin]).size
        assert_select "ul.grid li", preset.crew_jobs.size - tools
      end
    end
    get industry_page_path("construction")
    assert_select "section[aria-labelledby=preset-heading] li", text: "Check out a tool"
    get industry_page_path("auto-repair-shops")
    assert_select "section[aria-labelledby=preset-heading] li", text: "Check out a tool", count: 0
    get industry_page_path("cafes-restaurants")
    assert_select "section[aria-labelledby=preset-heading] li", text: "Log waste"
    get industry_page_path("plumbing-hvac-electrical")
    assert_select "section[aria-labelledby=preset-heading] li", text: "Use on a job"
  end

  test "signing up and signing in show what it does beside the form, except on the demo site" do
    [ new_user_registration_path, new_user_session_path ].each do |path|
      get path
      assert_select "aside[aria-label='About #{Brand.name}'] img[src*='marketing/count-phone']", 1, path
    end
    ENV["DEMO_SITE"] = "1"
    get new_user_session_path
    assert_select "aside[aria-label='About #{Brand.name}']", 0
  ensure
    ENV.delete("DEMO_SITE")
  end

  test "signing up from a business's page starts setup as that business type" do
    get new_user_registration_path(use_case: "salon_spa")
    post user_registration_path, params: { user: { name: "Sky", email: "sky@example.com", password: "correct horse battery", password_confirmation: "correct horse battery" } }
    user = User.find_by!(email: "sky@example.com")
    user.confirm
    sign_in user
    get new_organization_path
    assert_select "input[type=radio][name='organization[use_case]'][value=salon_spa][checked]"
  end

  test "an unknown business page is not found, and nobody can pick a business type that doesn't exist" do
    get "/for/spaceships"
    assert_response :not_found
    get new_user_registration_path(use_case: "spaceships")
    assert_nil session[:signup_use_case]
  end

  test "demo links appear once there's a demo site, each opening its business" do
    get industry_page_path("cafes-restaurants")
    assert_select "a", text: /Try Corner Café/, count: 0
    ENV["DEMO_SITE_URL"] = "https://demo.example.test/"
    get industry_page_path("cafes-restaurants")
    assert_select "a[href=?]", "https://demo.example.test/users/sign_in#demo-cafe", text: "Try Corner Café"
    get root_path
    assert_select "a[href=?]", "https://demo.example.test/users/sign_in", text: "Try the demo", minimum: 1
  end

  test "signed in, the home page opens the app and a business's page offers to" do
    org, user, = setup_org
    sign_in user
    get root_path
    assert_redirected_to "/o/#{org.slug}/"
    get industry_page_path("salons-spas")
    assert_select "a", text: "Open the app", minimum: 1
    assert_select "a", text: "Start free", count: 0, message: "sign-up would only turn a signed-in owner away"
    get features_path
    assert_select "a", text: "Start free", count: 0
  end

  test "with the shared demo account and no demo site, the demo links open it on the sign-in page" do
    ENV["DEMO_ACCOUNT"] = "1"
    get industry_page_path("cafes-restaurants")
    assert_select "a[href=?]", "/users/sign_in#demo-account-heading", text: "Try the demo account"
  ensure
    ENV.delete("DEMO_ACCOUNT")
  end

  test "the sitemap lists the public pages, and robots.txt points at it" do
    get sitemap_path
    assert_response :success
    assert_includes response.body, industry_page_url("plumbing-hvac-electrical")
    assert_includes response.body, features_url
    assert_includes response.body, compare_url
    assert_includes response.body, help_article_url("getting-started")
    get "/robots.txt"
    assert_includes response.body, "Sitemap: #{sitemap_url}"
  end

  test "the demo site asks not to be indexed" do
    ENV["DEMO_SITE"] = "1"
    get "/robots.txt"
    assert_includes response.body, "Disallow: /"
    get industry_page_path("salons-spas")
    assert_select "meta[name=robots][content=noindex]"
  ensure
    ENV.delete("DEMO_SITE")
  end

  private

  def place_names(places) = places.flat_map { |name, _kind, children| [ name, *place_names(children || []) ] }
end
