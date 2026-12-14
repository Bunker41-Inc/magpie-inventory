require "application_system_test_case"

# Accessibility audit: axe-core (WCAG 2.2 A/AA + best practices) on every
# screen reachable by following links from the dashboard, so new screens are
# covered automatically, plus signed-out pages, error states, dialogs, phone
# width and dark mode. Full findings: tmp/accessibility/report.txt.
#
# Shared by the test/system/accessibility*_test.rb files, which are split so CI's parallel system-test jobs
# share the work (script/system_test_shard.rb).
class AccessibilityTestCase < ApplicationSystemTestCase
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
      load_page(url)
      yield key if block_given?
      violations = axe_violations
      findings["#{key}  (#{url.sub(%r{\Ahttps?://[^/]+}, '')})"] = violations if violations.any?
      links.each { |href| queue << href unless seen.key?(pattern(href)) }
    end
    [ findings, seen ]
  end

  # A page that doesn't load at all shows Chrome's own error page, which axe then reports as a page with no main
  # landmark (once on CI, for /users/sign_in). One more try; a page that still doesn't load fails with Chrome's reason.
  def load_page(url)
    visit url
    return unless browser_error_page?
    visit url
    flunk "#{url} didn't load: #{page.evaluate_script("document.querySelector('.error-code')?.textContent")}" if browser_error_page?
  end

  def browser_error_page? = page.evaluate_script("location.protocol") == "chrome-error:"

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
