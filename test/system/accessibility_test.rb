require "application_system_test_case"

# Accessibility audit: axe-core (WCAG 2.2 A/AA + best practices) on every
# screen reachable by following links from the dashboard, so new screens are
# covered automatically, plus signed-out pages, error states, dialogs, phone
# width and dark mode. Full findings: tmp/accessibility/report.txt.
class AccessibilityTest < ApplicationSystemTestCase
  include AccessibilityAudit

  # Links that download files, redirect elsewhere or end the session.
  SKIP = [
    %r{/users/sign_out}, %r{/files/}, %r{/go/}, %r{/s/[^/]+\z}, %r{\.(pdf|csv|xlsx|zip|json|png|svg|webp)\z},
    %r{/pdf\z}, %r{/sheet\z}, %r{/snapshot\z}, %r{/imports/template\z}, %r{/exports/\d+\z}, %r{/rails/}, %r{/api/}
  ].freeze
  QUERY_STATES = %w[tab view filter stock kit_id group cleared].freeze
  MAX_PAGES = 400

  setup do
    build_world
    sign_in_as @user
  end

  test "every screen reachable from the app passes axe" do
    findings, visited = crawl(in_org(@org, "/"), extra: [ in_org(@org, "/items/#{@item.id}/history"), "/account", "/organizations/new",
                                                       in_org(@org, "/counts/#{@review_count.id}/review?filter=all"),
                                                       in_org(@org, "/purchase_orders/#{@short_po.id}"), in_org(@org, "/counts/#{@done_count.id}/order"),
                                                       "/invitations/#{@invitation_token}", "/support", in_org(@org, "/more"),
                                                       in_org(@org, "/use"), in_org(@org, "/use?kit_id=#{@kit.id}"), in_org(@org, "/restock"), in_org(@org, "/kits"),
                                                       in_org(@org, "/products/#{@group.id}"), in_org(@org, "/products/#{@group.id}?stock=1"),
                                                       in_org(@org, "/imports/#{@sales.id}"), in_org(@org, "/waste"),
                                                       in_org(@org, "/imports/#{@stock_import.id}"), "/join/#{@invite_link.token}",
                                                       in_org(@org, "/notifications?tab=attention&group=#{@alert_group.key}"),
                                                       in_org(@org, "/notifications?tab=attention&cleared=today"), in_org(@org, "/scan") ])
    report("crawl", findings, visited)
    assert_includes visited.keys, "/o/:org/scan" # no link leads there: the tab bar's Scan button does
    assert_operator visited.size, :>=, 90, "the crawl should reach most screens (reached #{visited.size})"
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
  end

  test "phone width in dark mode: every screen passes axe and reflows at 320px" do
    @user.update!(preferences: @user.preferences.merge("theme" => "dark"))
    viewport(320, 800)
    overflowing = []
    findings, visited = crawl(in_org(@org, "/"), extra: [ "/account", in_org(@org, "/counts/#{@review_count.id}/review?filter=all"),
                                                       in_org(@org, "/notifications?tab=attention&group=#{@alert_group.key}"),
                                                       in_org(@org, "/scan") ]) do |key|
      overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      overflowing << "#{key} (#{overflow}px)" if overflow.positive?
    end
    report("phone-dark", findings, visited)
    assert_includes visited.keys, "/o/:org/scan"
    assert_operator visited.size, :>=, 90
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
    assert overflowing.empty?, "Horizontal scrolling at 320px (WCAG 1.4.10): #{overflowing.join(', ')}"
  ensure
    reset_viewport
  end

  # Crew screens (ADR-033) at the smallest phone width: everything a crew
  # member can reach, with the waste form open on an item.
  test "crew screens pass axe and reflow at 320px" do
    crew = create_user(name: "Casey Crew")
    add_member(@org, crew, "crew")
    plain = @org.items.active.where(serialized: false, track_lots: false).first
    logout(:user)
    sign_in_as crew
    viewport(320, 800)
    overflowing = []
    findings, visited = crawl(in_org(@org, "/"), extra: [ in_org(@org, "/waste?item_id=#{plain.id}"), in_org(@org, "/deliveries") ]) do |key|
      overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      overflowing << "#{key} (#{overflow}px)" if overflow.positive?
    end
    report("crew", findings, visited)
    assert_includes visited.keys, "/o/:org/waste"
    assert_operator visited.size, :>=, 15
    assert findings.empty?, "Accessibility violations on #{findings.size} of #{visited.size} pages:\n#{format_violations(findings)}"
    assert overflowing.empty?, "Horizontal scrolling at 320px (WCAG 1.4.10): #{overflowing.join(', ')}"
  ensure
    reset_viewport
  end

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
    [ "/", "/features", "/compare", "/open-source", *Marketing::INDUSTRIES.map { |i| "/for/#{i.slug}" },
      *Marketing::COMPETITORS.map { |c| "/#{c.slug}" }, "/learn", *LearnArticle.all.map { |a| "/learn/#{a.slug}" } ].each do |path|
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

    logout(:user)
    viewport(320, 800)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-color-scheme", value: "dark" } ])
    [ "/", "/beta", "/legal/terms", "/legal/privacy", "/users/sign_up" ].each do |path|
      visit path
      check.(path)
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "sideways scrolling on #{path}"
    end
    assert findings.empty?, format_violations(findings)
  ensure
    ENV.delete("BETA")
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

    [ "/", "/features", "/compare", "/open-source", *Marketing::INDUSTRIES.map { |i| "/for/#{i.slug}" },
      *Marketing::COMPETITORS.map { |c| "/#{c.slug}" }, "/learn", *LearnArticle.all.map { |a| "/learn/#{a.slug}" },
      "/users/sign_in", "/users/sign_up", "/users/password/new", "/users/confirmation/new", "/users/unlock/new",
      "/users/password/edit?reset_password_token=#{reset_token}", "/legal/terms", "/legal/privacy", "/help", "/help?q=count", *HelpArticle.all.map { |g| "/help/#{g.slug}" },
      "/invitations/#{@invitation_token}", "/invitations/not-a-token", "/join/#{@invite_link.token}", "/join/not-a-token",
      "/o/#{@org.slug}/items/999999", "/no-such-page" ].each do |path|
      visit path
      check.(path)
    end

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

  private

  # Lets a test reach the server's error responses for fields the browser
  # would otherwise stop at (required, minlength).
  def skip_browser_validation
    page.execute_script("document.querySelectorAll('form').forEach(f => f.noValidate = true)")
  end

  # Breadth-first over same-origin GET links, one visit per URL pattern
  # (numeric ids collapsed; tab/view/filter kept as separate states).
  def crawl(start, extra: [])
    queue = [ start, *extra ]
    seen = {}
    findings = {}
    while (url = queue.shift) && seen.size < MAX_PAGES
      key = pattern(url)
      next if seen.key?(key)
      seen[key] = url
      visit url
      yield key if block_given?
      violations = axe_violations
      findings["#{key}  (#{url.sub(%r{\Ahttps?://[^/]+}, '')})"] = violations if violations.any?
      links.each { |href| queue << href unless seen.key?(pattern(href)) }
    end
    [ findings, seen ]
  end

  def links
    hrefs = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("a[href]"))
        .filter(a => !a.dataset.turboMethod && !a.hasAttribute("download") && a.target !== "_blank")
        .map(a => a.href.split("#")[0])
    JS
    host = URI(page.current_url).host
    hrefs.uniq.select do |href|
      uri = URI(href) rescue next
      uri.host == host && %w[http https].include?(uri.scheme) && SKIP.none? { |re| re.match?(uri.path) }
    end
  end

  def pattern(url)
    uri = URI(url)
    path = uri.path.sub(%r{\A/o/[^/]+}, "/o/:org").gsub(%r{/\d+(?=/|\z)}, "/:id")
    states = Rack::Utils.parse_query(uri.query.to_s).slice(*QUERY_STATES).sort
    states.any? ? "#{path}?#{states.map { |k, v| "#{k}=#{v}" }.join('&')}" : path
  end

  def report(name, findings, visited)
    dir = Rails.root.join("tmp/accessibility")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("#{name}.txt"), "#{visited.size} pages checked\n#{visited.keys.sort.join("\n")}\n\n#{format_violations(findings)}\n")
  end

  def plain_line(count) = count.lines.joins(:item).where(items: { serialized: false }).order(:id).first

  # One of most things, so the crawl finds a page for every screen.
  def build_world
    @user = create_user(name: "Alex Owner")
    @org = Organizations::Setup.call(user: @user, name: "Harbor Tools", use_case: "tools_equipment")
    @owner = @org.memberships.find_by!(user: @user)
    Organizations::SampleData.new(@user).populate(@org)
    @org.update!(require_adjustment_approval: true, features: Organization::FEATURES.keys)
    @shop = @org.locations.order(:id).first
    @item = @org.items.order(:id).first
    @item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "photo.png", content_type: "image/png")
    @item.update!(min_quantity: 1_000) # low stock alert
    @org.reorder_levels.create!(item: @item, location: @shop, min_quantity: 500, reorder_quantity: 50) # minimum by location, low
    @packed = @org.items.where(serialized: false, track_lots: false).order(:id).first # packs (ADR-026)
    case_pack = @packed.item_packs.create!(organization: @org, name: "Case", quantity: 12, for_ordering: true)
    @packed.item_barcodes.create!(organization: @org, value: "CASE-A11Y", item_pack: case_pack)

    kg = @org.units.find_by(abbreviation: "kg") || @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 2)
    @org.custom_field_definitions.create!(name: "Asset tag", field_type: "text")
    @org.custom_field_definitions.create!(name: "Color", field_type: "dropdown", options: %w[Red Blue])
    flour = create_item(@org, name: "Flour", unit: kg, track_lots: true, track_expiry: true)
    flour.lots.create!(organization: @org, number: "L1", expires_on: Date.current + 3)
    drill = create_item(@org, name: "Cordless drill", item_type: "equipment", serialized: true)
    unit = drill.item_units.create!(organization: @org, serial_number: "DR-1", status: "retired")
    post_stock(@org, @owner, ledger_line(drill, @shop, 1, "initial", item_unit: unit))

    manager = add_member(@org, nil, "manager")
    member = add_member(@org, nil, "member")
    @org.roles.create!(name: "Night shift", permissions: %w[stock.adjust])
    @invitation_token = @org.invitations.create!(email: "new-person@example.com", role: @org.roles.find_by!(key: "member"), invited_by: @user).token
    # ADR-034: a product with sizes, a kit and a sales import, so their screens are crawled.
    variants = Items::Variants.new(organization: @org, actor: @owner, name: "Work shirt", options: [ { "name" => "Size", "values" => "M, L" }, { "name" => "Colour", "values" => "Navy" } ], shared: {})
    variants.save or raise variants.errors.full_messages.to_sentence
    @group = variants.group
    plain = @org.items.active.where(serialized: false, track_lots: false).first
    @kit = @org.kits.create!(name: "Service kit", lines_attributes: [ { item_id: plain.id, quantity: 1 } ])
    sold = ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new([ "sales", ".csv" ]).tap { |t| t.write("Item,Qty\n#{plain.name},1\nOld hat,2\n"); t.rewind }, filename: "sales.csv", type: "text/csv")
    @sales = Imports::Ingest.call(organization: @org, user: @user, file: sold, kind: "sales")
    @sales.update!(options: @sales.options.merge("default_location_id" => @shop.id))
    Imports::Validate.call(@sales)
    # ADR-077 and the import preview's place, unit and pack lines.
    @invite_link = @org.invite_links.create!(role: @org.role_for(:crew), created_by: @user, location_ids: [ @shop.id ])
    cafe = Rack::Test::UploadedFile.new(Rails.root.join("test/fixtures/files/cafe_stock.csv"), "text/csv")
    @stock_import = Imports::Ingest.call(organization: @org, user: @user, file: cafe)
    @stock_import.update!(options: @stock_import.options.merge("default_location_id" => @shop.id))
    Imports::Validate.call(@stock_import)

    vendor = @org.vendors.create!(name: "Acme Supply")
    po = @org.purchase_orders.create!(vendor:, ship_to_location: @shop)
    po.lines.create!(organization: @org, item: @item, quantity_ordered: 5, unit_cost: 3)
    Purchasing::Workflow.submit!(po:, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po:, actor: @owner)

    @review_count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name: "Year end").tap(&:save).count
    Counts::RecordEntry.call(count: @review_count, actor: @owner, client_uuid: "a", line: plain_line(@review_count), quantity: 3)
    Counts::RecordEntry.call(count: @review_count, actor: @owner, client_uuid: "found", code: "NEW-CODE-1", quantity: 2, location: nil, source: "scan")
    Counts::Workflow.submit!(count: @review_count, actor: @owner)
    @done_count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name: "Spot check").tap(&:save).count
    Counts::RecordEntry.call(count: @done_count, actor: @owner, client_uuid: "b", line: plain_line(@done_count), quantity: 2)
    Counts::Workflow.submit!(count: @done_count, actor: @owner)
    Counts::Analysis.for(@done_count.reload).rows.select(&:needs_attention?).each do |row|
      resolution = row.line.item.serialized? ? "keep" : "adjust" # serial items are counted by scanning serials
      Counts::Workflow.resolve!(count: @done_count, actor: @owner, line: row.line, resolution:, note: "Recounted")
    end
    Counts::Complete.call(count: @done_count, actor: @owner)
    # Support access (ADR-029): an open grant, and the signed-in user is staff for the support list.
    SupportGrant.grant!(organization: @org, by: @user, access: "view", days: "3", note: "Help with labels")
    @user.update!(staff: true)
    # Made from the finished count, then closed with a line short (ADR-028).
    @short_po = @org.purchase_orders.create!(vendor:, ship_to_location: @shop, stock_count: @done_count)
    short_line = @short_po.lines.create!(organization: @org, item: @item, quantity_ordered: 4, unit_cost: 3)
    Purchasing::Workflow.submit!(po: @short_po, actor: @owner)
    Purchasing::Workflow.mark_ordered!(po: @short_po, actor: @owner)
    Purchasing::Receive.call(po: @short_po, actor: @owner, location: @shop, quantities: { short_line.id => 1 }, idempotency_key: "short-po")
    Purchasing::Workflow.close!(po: @short_po.reload, actor: @owner)
    Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name: "Cycle A").save
    @org.count_templates.create!(name: "Weekly cycle", frequency: "weekly", interval: 1, next_run_on: Date.current + 3, created_by: @user)

    person = @org.people.create!(name: "Pat Field")
    Checkouts::CheckOut.new(organization: @org, actor: @owner, item: drill, location: @shop, item_unit: unit, person:,
                            due_at: 3.days.from_now, idempotency_key: "co").save

    a = Inventory::Adjustment.new(change: "remove", quantity: "1", reason: "damage", note: "Cracked")
    a.organization, a.actor, a.item, a.location, a.idempotency_key = @org, member, @item, @shop, "req-1"
    a.save
    b = Inventory::Adjustment.new(change: "add", quantity: "2", reason: "found")
    b.organization, b.actor, b.item, b.location, b.idempotency_key = @org, member, @item, @shop, "req-2"
    b.save
    Inventory::AdjustmentApproval.approve!(request: b.request, actor: manager)

    Imports::Ingest.call(organization: @org, user: @user, file: Rack::Test::UploadedFile.new(file_fixture("sortly_export.csv"), "text/csv"))
    @org.exports.create!(user: @user, kind: "full_inventory", format: "xlsx")
    @org.saved_reports.create!(user: @user, report_key: "low_stock", name: "My low stock", filters: {})
    ApiToken.issue!(organization: @org, user: @user, name: "Scanner", scopes: %w[read])
    @org.webhook_endpoints.create!(url: "https://93.184.216.34/hook", events: [ "adjustment_request.status_changed" ])
    Alerts::Evaluator.run(@org) if defined?(Alerts::Evaluator) && Alerts::Evaluator.respond_to?(:run)
    # Needs attention's groups, a group's own page and Cleared today (ADR-079).
    Alerts::Evaluator.check_stock(@org, @org.items.pluck(:id))
    Alerts::Evaluator.daily(@org)
    Alerts::Evaluator.open!(@org, kind: "low_stock", key: "a11y:cleared", title: "Gloves is low")
    Alerts::Evaluator.resolve!(@org, "a11y:cleared", "restocked")
    @alert_group = Alerts::Groups.new(@org, membership: @owner).all.find(&:stock?)
  end
end
