require_relative "accessibility_test_case"

# Signed-out, public, demo, beta and legal pages, error states, dialogs and menus, and the keyboard. The audit itself: accessibility_test_case.rb.
class AccessibilityPagesAndStatesTest < AccessibilityTestCase
  # The demo site's sign-in (ADR-035): the business picker, at desktop and the smallest phone width.
  test "the demo site's sign-in passes axe and reflows at 320px" do
    logout(:user)
    ENV["DEMO_SITE"] = "1"
    visit "/users/sign_in"
    assert_selector "h1", text: "as your kind of business"
    assert_empty axe_violations
    viewport(320, 800)
    visit "/users/sign_in"
    assert_empty axe_violations
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  ensure
    ENV.delete("DEMO_SITE")
    reset_viewport
  end

  # The demo account (ADR-046): its box on the sign-in page, then its banner and the settings it can't change, at
  # desktop and the smallest phone width in dark mode.
  test "the demo account's sign-in and pages pass axe and reflow at 320px in dark mode" do
    logout(:user)
    ENV["DEMO_ACCOUNT"] = "1"
    demo = Demo::Account.reset!(out: nil)
    visit "/users/sign_in"
    assert_selector "h2", text: "Just looking?"
    assert_empty axe_violations
    click_on "Open the demo account"
    assert_selector "aside[aria-label='About the demo account']"
    assert_empty axe_violations
    viewport(320, 800)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: "dark" } ])
    [ in_org(demo, "/"), in_org(demo, "/settings/organization") ].each do |path|
      visit path
      assert_empty axe_violations, path
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), path
    end
    logout(:user)
    visit "/users/sign_in"
    assert_empty axe_violations
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  ensure
    ENV.delete("DEMO_ACCOUNT")
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
    reset_viewport
  end

  # The public site (ADR-036) at the smallest phone width, in dark mode: axe and no sideways scrolling.
  test "the public site passes axe and reflows at 320px in dark mode" do
    logout(:user)
    viewport(320, 800)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: "dark" } ])
    findings = {}
    [ "/", "/features", "/compare", "/open-source", "/open-source-inventory-software", "/sponsors", "/sponsors/thanks", *Marketing::INDUSTRIES.map { |i| "/for/#{i.slug}" },
      *Marketing::COMPETITORS.map { |c| "/#{c.slug}" }, *Marketing::CITIES.map { |c| "/inventory-software/#{c.slug}" }, "/inventory-software/canada", "/inventory-count-app", "/learn", *LearnArticle.all.map { |a| "/learn/#{a.slug}" } ].each do |path|
      visit path
      violations = axe_violations
      findings[path] = violations if violations.any?
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "sideways scrolling on #{path}"
    end
    assert findings.empty?, format_violations(findings)
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
    reset_viewport
  end

  # The beta (ADR-037): its label and page, the Terms and Privacy Policy, and
  # "Send feedback" with an error, at desktop and at 320px in dark mode.
  test "the beta pages, legal pages and feedback pass axe and reflow at 320px in dark mode" do
    ENV["BETA"] = "1"
    ENV["CHECK_IN_EMAILS"] = "1"
    findings = {}
    check = ->(name) { (v = axe_violations).any? && findings[name] = v }
    visit in_org(@org, "/")
    assert_selector "aside a", text: "Beta"
    check.("dashboard with the beta label")
    visit in_org(@org, "/feedback/new")
    skip_browser_validation
    within("main") { click_on "Send feedback" }
    assert_selector "[role=alert]", text: "is empty"
    check.("feedback with an error")
    visit in_org(@org, "/notification_settings")
    assert_selector "label", text: "Getting-started emails"
    check.("notification settings with getting-started emails")

    logout(:user)
    viewport(320, 800)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: "dark" } ])
    [ "/", "/beta", "/legal/terms", "/legal/privacy", "/users/sign_up", "/emails/getting-started/#{CheckIns.off_token(@user)}" ].each do |path|
      visit path
      check.(path)
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "sideways scrolling on #{path}"
    end
    assert findings.empty?, format_violations(findings)
  ensure
    ENV.delete("BETA")
    ENV.delete("CHECK_IN_EMAILS")
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
    reset_viewport
  end

  test "signed-out pages pass axe" do
    logout(:user)
    otp_user = create_user(email: "two-step@example.com", password: "correct horse battery")
    otp_user.update!(otp_secret: ROTP::Base32.random, otp_enabled_at: Time.current)
    reset_token = @user.send(:set_reset_password_token)
    findings = {}
    check = ->(name) { (v = axe_violations).any? && findings[name] = v }

    [ "/", "/features", "/compare", "/open-source", "/open-source-inventory-software", "/sponsors", "/sponsors/thanks", *Marketing::INDUSTRIES.map { |i| "/for/#{i.slug}" },
      *Marketing::COMPETITORS.map { |c| "/#{c.slug}" }, *Marketing::CITIES.map { |c| "/inventory-software/#{c.slug}" }, "/inventory-software/canada", "/inventory-count-app", "/learn", *LearnArticle.all.map { |a| "/learn/#{a.slug}" },
      "/users/sign_in", "/users/sign_up", "/users/password/new", "/users/confirmation/new", "/users/unlock/new",
      "/users/password/edit?reset_password_token=#{reset_token}", "/legal/terms", "/legal/privacy", "/help", "/help?q=count", *HelpArticle.all.map { |g| "/help/#{g.slug}" },
      "/invitations/#{@invitation_token}", "/invitations/not-a-token", "/join/#{@invite_link.token}", "/join/not-a-token",
      "/emails/getting-started/#{CheckIns.off_token(@user)}", "/emails/getting-started/not-a-token",
      "/o/#{@org.slug}/items/999999", "/no-such-page" ].each do |path|
      visit path
      check.(path)
    end

    visit "/emails/getting-started/#{CheckIns.off_token(@user)}"
    click_on "Turn these emails off"
    assert_text "you won't get these emails any more"
    check.("getting-started emails turned off")

    visit "/users/sign_in"
    fill_in "Email", with: @user.email
    fill_in "Password", with: "wrong password"
    click_on "Sign in"
    assert_selector "[data-toast-message]"
    check.("sign in failed")

    visit "/users/sign_up"
    skip_browser_validation
    click_on "Create account"
    check.("sign up with errors")

    visit "/users/sign_in"
    fill_in "Email", with: otp_user.email
    fill_in "Password", with: "correct horse battery"
    click_on "Sign in"
    assert_current_path "/users/two_factor"
    check.("two-step code")

    assert findings.empty?, "Accessibility violations:\n#{format_violations(findings)}"
  end

  test "error states, dialogs and menus pass axe" do
    findings = {}
    check = ->(name) { (v = axe_violations).any? && findings[name] = v }

    visit in_org(@org, "/items/new")
    skip_browser_validation
    click_on "Add item"
    assert_selector "[aria-invalid=true]"
    check.("item form with errors")

    visit in_org(@org, "/items")
    # Open menus cover the controls behind them on purpose, so target-size
    # (which flags partly covered targets) doesn't apply to these states.
    overlay = ->(name) { (v = axe_violations(disable: %w[target-size])).any? && findings[name] = v }
    find("summary", text: "Harbor Tools").click
    overlay.("organization menu open")
    find("summary", text: "Filter").click
    overlay.("filters open")
    click_on "New category"
    assert_selector "dialog[open]"
    check.("new category dialog")

    visit in_org(@org, "/items/#{@item.id}")
    find("summary[aria-label='More actions']").click
    overlay.("item actions menu")
    find("#minimums summary", text: "Change").click
    check.("minimum change form open")

    cycle = @org.stock_counts.find_by!(name: "Cycle A")
    visit in_org(@org, "/counts/#{cycle.id}?q=#{CGI.escape(@packed.name)}")
    first("summary", text: "Count in packs").click
    check.("count in packs open")

    visit in_org(@org, "/adjustment_requests")
    check "Select all"
    check.("approvals with selection bar")

    # An approved order, ready to email to the vendor or mark ordered, with its expected date (ADR-074).
    vendor = @org.vendors.find_by!(name: "Acme Supply")
    vendor.update!(email: "orders@acme.example", lead_time_days: 4)
    approved = @org.purchase_orders.create!(vendor:, ship_to_location: @shop)
    approved.lines.create!(organization: @org, item: @item, quantity_ordered: 2, unit_cost: 3)
    Purchasing::Workflow.submit!(po: approved, actor: @owner)
    visit in_org(@org, "/purchase_orders/#{approved.id}")
    assert_selector "#send-order", text: "Ready to send"
    check.("approved order ready to send")

    viewport(390, 844)
    visit in_org(@org, "/")
    find("a.tab-item", text: "More").click
    assert_selector "dialog#more-menu[open]"
    check.("phone more menu")

    assert findings.empty?, "Accessibility violations:\n#{format_violations(findings)}"
  ensure
    reset_viewport
  end

  test "keyboard: skip link, focus after page changes and form errors, dialogs close with Escape" do
    visit in_org(@org, "/items")
    find("body").send_keys(:tab)
    assert_equal "Skip to content", page.evaluate_script("document.activeElement.textContent.trim()")
    page.send_keys(:enter)
    assert_selector "#main:focus"

    # A Turbo page change starts focus at the content and announces the page.
    find("nav[aria-label='Primary'] a", text: "Locations", match: :first).click
    assert_title(/Locations/)
    assert_selector "#main:focus"
    assert_selector "#announcer [aria-live=polite] p", text: /Locations/, visible: :all

    # A form returned with errors puts focus on its error summary.
    visit in_org(@org, "/items/new")
    skip_browser_validation
    click_on "Add item"
    assert_selector "[aria-invalid=true]"
    assert_selector "main [role=alert]:focus"

    # Saved messages are announced even though Turbo replaced the page.
    fill_in "Name", with: "Keyboard test item"
    click_on "Add item"
    assert_selector "#announcer [aria-live=polite] p", text: /saved|created|added/i, visible: :all

    # Dialogs: Escape closes and focus returns to the opener.
    visit in_org(@org, "/items")
    opener = find("a", text: "New category")
    opener.click
    assert_selector "dialog[open]"
    page.send_keys(:escape)
    assert_no_selector "dialog[open]"
    assert_equal "New category", page.evaluate_script("document.activeElement.textContent.trim()")
  end
end
