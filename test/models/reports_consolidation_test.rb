require "test_helper"

# ADR-069 folded sixteen reports into six (plus the module reports), and moved the audit log and user activity to
# Settings. The views that replaced the old reports must give the same rows, row counts, totals and period notes.
# test/fixtures/files/reports_before_adr069.json was written by the old reports (1.10.0, at f75c488) from this same
# world, before they were folded; each case names the old report and filters it was taken from.
class ReportsConsolidationTest < ActiveSupport::TestCase
  BASE = Time.utc(2026, 11, 20, 15)
  GOLDEN = Rails.root.join("test/fixtures/files/reports_before_adr069.json")

  # name => [old report, old filters, as, new report, new filters]. Symbols in filters are records of the world below.
  CASES = {
    "inventory summary" => [ "inventory_summary", {}, :owner, "inventory_summary", {} ],
    "inventory summary at the shop" => [ "inventory_summary", { location_id: :shop }, :owner, "inventory_summary", { location_id: :shop } ],
    "inventory summary, van manager" => [ "inventory_summary", {}, :manager, "inventory_summary", {} ],
    "inventory summary, no costs" => [ "inventory_summary", {}, :member, "inventory_summary", {} ],
    "locations" => [ "locations", {}, :owner, "inventory_summary", { view: "locations" } ],
    "locations in the shop" => [ "locations", { location_id: :shop }, :owner, "inventory_summary", { view: "locations", location_id: :shop } ],
    "locations, van manager" => [ "locations", {}, :manager, "inventory_summary", { view: "locations" } ],
    "valuation" => [ "valuation", {}, :owner, "valuation", {} ],
    "valuation of tools" => [ "valuation", { category_id: :tools }, :owner, "valuation", { category_id: :tools } ],
    "low stock" => [ "low_stock", {}, :owner, "low_stock", {} ],
    "low stock at the van" => [ "low_stock", { location_id: :van }, :owner, "low_stock", { location_id: :van } ],
    "movements" => [ "movements", {}, :owner, "movements", {} ],
    "movements out, since October" => [ "movements", { kind: "transfer_out", date_from: "2026-10-01" }, :owner,
                                        "movements", { kind: "transfer_out", date_from: "2026-10-01" } ],
    "movements, van manager" => [ "movements", {}, :manager, "movements", {} ],
    "transfers" => [ "transfers", {}, :owner, "movements", { view: "transfers" } ],
    "transfers touching the van" => [ "transfers", { location_id: :van }, :owner, "movements", { view: "transfers", location_id: :van } ],
    "transfers since November" => [ "transfers", { date_from: "2026-11-01" }, :owner, "movements", { view: "transfers", date_from: "2026-11-01" } ],
    "transfers by the member" => [ "transfers", { user_id: :member_user }, :owner, "movements", { view: "transfers", user_id: :member_user } ],
    "waste" => [ "waste", {}, :owner, "movements", { view: "waste" } ],
    "waste since September" => [ "waste", { date_from: "2026-09-01" }, :owner, "movements", { view: "waste", date_from: "2026-09-01" } ],
    "waste, damaged" => [ "waste", { kind: "damage", date_from: "2026-09-01" }, :owner, "movements", { view: "waste", kind: "damage", date_from: "2026-09-01" } ],
    "waste of fasteners" => [ "waste", { category_id: :fasteners, date_from: "2026-09-01" }, :owner,
                          "movements", { view: "waste", category_id: :fasteners, date_from: "2026-09-01" } ],
    "waste, no costs" => [ "waste", { date_from: "2026-09-01" }, :member, "movements", { view: "waste", date_from: "2026-09-01" } ],
    "waste, van manager" => [ "waste", { date_from: "2026-09-01" }, :manager, "movements", { view: "waste", date_from: "2026-09-01" } ],
    "count differences" => [ "count_variance", {}, :owner, "count_accuracy", { view: "differences" } ],
    "count differences on the shelf" => [ "count_variance", { location_id: :shelf }, :owner, "count_accuracy", { view: "differences", location_id: :shelf } ],
    "count differences, one count" => [ "count_variance", { stock_count_id: :first_count }, :owner, "count_accuracy", { view: "differences", stock_count_id: :first_count } ],
    "count accuracy" => [ "count_accuracy", {}, :owner, "count_accuracy", {} ],
    "count accuracy since November" => [ "count_accuracy", { date_from: "2026-11-01" }, :owner, "count_accuracy", { date_from: "2026-11-01" } ],
    "accuracy trend" => [ "accuracy_trend", {}, :owner, "count_accuracy", { view: "trend" } ],
    "accuracy trend by category, weekly" => [ "accuracy_trend", { kind: "category", status: "week" }, :owner,
                                              "count_accuracy", { view: "trend", kind: "category", status: "week" } ],
    "accuracy trend inside the shop" => [ "accuracy_trend", { location_id: :shop }, :owner, "count_accuracy", { view: "trend", location_id: :shop } ],
    "accuracy trend, van manager" => [ "accuracy_trend", {}, :manager, "count_accuracy", { view: "trend" } ],
    "usage" => [ "usage", {}, :owner, "usage", {} ],
    "usage since September at the van" => [ "usage", { date_from: "2026-09-01", location_id: :van }, :owner,
                                            "usage", { date_from: "2026-09-01", location_id: :van } ],
    "dead stock" => [ "usage", { kind: "unused" }, :owner, "usage", { view: "inactive", kind: "unused", days: "30" } ],
    "dead stock, van manager" => [ "usage", { kind: "unused" }, :manager, "usage", { view: "inactive", kind: "unused", days: "30" } ],
    "user activity" => [ "user_activity", {}, :owner, "user_activity", {} ],
    "audit log" => [ "audit_log", {}, :owner, "audit_log", {} ]
  }.freeze

  # The dead stock view lost two columns that were always 0 there (Times used, Used) and its total's name.
  LOOSE = [ "dead stock", "dead stock, van manager" ].freeze

  # Columns that changed for other reasons after the recording: folders became categories (ADR-066), so Inventory
  # summary's Folder column went, and usage gained a Job reference column (ADR-064). Every other value must match.
  LATER = { removed: { "Folder" => "folder" }, added: { "Job reference" => "job_reference" } }.freeze

  setup do
    @clock = Inventory::Clock.method(:now)
    Inventory::Clock.define_singleton_method(:now) { Time.current }
    build_world
  end

  teardown { Inventory::Clock.define_singleton_method(:now, @clock) }

  test "each merged view says what the report it replaced said" do
    golden = JSON.parse(GOLDEN.read)
    assert_equal CASES.keys.sort, golden.keys.sort
    travel_to(BASE) do
      CASES.each do |name, (_old_key, _old_filters, as, key, filters)|
        report = Reports.find(key).build(organization: @org, membership: member(as), filters: resolve(filters))
        before, now = later_columns(golden.fetch(name), :removed), later_columns(snapshot(report), :added)
        if LOOSE.include?(name)
          kept = report.visible_columns.map { |c| c.key.to_s } + [ "unit" ]
          before, now = [ before, now ].map { |s| { rows: s["rows"].map { |row| row.slice(*kept) }, count: s["count"], totals: s["summary"]&.values } }
        end
        assert_equal before, now, name
      end
    end
  end

  test "downloads of a merged view have the rows on screen, under the report's name and the view's" do
    travel_to(BASE) do
      report = Reports.find("movements").build(organization: @org, membership: @owner, filters: { view: "waste", date_from: "2026-09-01" })
      csv = CSV.parse(Reports::Exporter.new(report).csv)
      assert_equal [ "When", "Item", "Location", "Why", "Amount", "Value", "By", "Note" ], csv.first
      assert_equal [ [ "Gloves", "Damaged", "2", "4" ], [ "Tape", "Lost", "1", "5" ], [ "Tape", "Spilled or dropped", "1", "5" ], [ "Screws", "Expired", "10", "1" ] ],
                   csv.drop(1).map { |row| row.values_at(1, 3, 4, 5) }
      assert_equal "Stock movements: Waste and write-offs", report.title
      assert_equal "movements-waste", report.file_key
      assert_equal({ view: "waste", date_from: "2026-09-01" }, report.filters)
      assert_equal({ date_from: "2026-09-01" }, report.applied_filters)
      assert_equal({ view: "transfers", date_from: "2026-09-01" }, report.view_params("transfers"), "the dates carry over; why doesn't")
      assert_equal({ date_from: "2026-09-01" }, report.view_params("all"))
    end
  end

  test "the inactive view: stock that hasn't moved in 90 days unless picked, most valuable first" do
    travel_to(BASE) do
      inactive = Reports.find("usage").build(organization: @org, membership: @owner, filters: { view: "inactive" })
      assert_equal [ "Item", "SKU", "Location", "Last moved", "On hand", "Value on hand" ], inactive.visible_columns.map(&:label)
      # The idle widget and the free sample, and the drill in the van: a count only adjusted it there, and fixing
      # the record isn't moving stock. The count 8 days ago found the widget right, so nothing moved.
      assert_equal [ [ "Drill", "Van", 1, BASE - 130.days ], [ "Idle widget", "Back room", 4, BASE - 130.days ],
                     [ "Free sample", "Back room", 3, BASE - 130.days ] ],
                   inactive.rows.map { |r| r.values_at(:item, :location, :on_hand, :last_used) }
      assert_equal({ "Value of inactive stock" => [ 62, :money ] }, inactive.summary)
      assert_equal "Stock on hand that hasn't moved in the last 90 days (since Aug 22, 2026).", inactive.period_note

      ten = Reports.find("usage").build(organization: @org, membership: @owner, filters: { view: "inactive", days: "10" })
      # In 10 days the van's drill and gloves were only counted, which doesn't make them active.
      assert_equal [ [ "Drill", "Shop › Shelf A", BASE - 15.days ], [ "Drill", "Van", BASE - 130.days ], [ "Tape", "Van", BASE - 20.days ],
                     [ "Gloves", "Van", BASE - 60.days ], [ "Idle widget", "Back room", BASE - 130.days ],
                     [ "Free sample", "Back room", BASE - 130.days ] ], ten.rows.map { |r| r.values_at(:item, :location, :last_used) }
      assert_equal 6, ten.count

      used = Reports.find("usage").build(organization: @org, membership: @owner, filters: { view: "inactive", days: "10", kind: "unused" })
      assert_equal "Last used", used.visible_columns[3].label
      assert_includes used.rows.map { |r| r[:item] }, "Gloves", "the van's gloves were counted, not used"
      assert_nil Reports.find("usage").build(organization: @org, membership: @member, filters: { view: "inactive" }).summary, "no costs, no value"
    end
  end

  test "the migration points saved views and exports of folded reports at the report and view that replaced them" do
    require Rails.root.join("db/migrate/20261208161907_fold_reports_into_six").to_s
    row = ->(key, filters) { { organization_id: @org.id, user_id: @owner_user.id, report_key: key, name: key, filters:, created_at: Time.current, updated_at: Time.current } }
    SavedReport.insert_all!([ row.("transfers", { "location_id" => @van.id.to_s }), row.("waste", { "kind" => "expired" }), row.("locations", {}),
                              row.("count_variance", {}), row.("accuracy_trend", { "kind" => "category" }), row.("usage", { "kind" => "unused" }),
                              row.("usage", {}), row.("audit_log", { "user_id" => "1" }), row.("retired", {}) ])
    export = @org.exports.create!(user: @owner_user, kind: "waste", format: "csv", filters: { "date_from" => "2026-11-01" })

    FoldReportsIntoSix.new.up
    assert_equal [ [ "transfers", "movements", { "view" => "transfers", "location_id" => @van.id.to_s } ], [ "waste", "movements", { "view" => "waste", "kind" => "expired" } ],
                   [ "locations", "inventory_summary", { "view" => "locations" } ], [ "count_variance", "count_accuracy", { "view" => "differences" } ],
                   [ "accuracy_trend", "count_accuracy", { "view" => "trend", "kind" => "category" } ],
                   [ "usage", "usage", { "view" => "inactive", "kind" => "unused", "days" => "30" } ], [ "usage", "usage", {} ], [ "audit_log", "audit_log", { "user_id" => "1" } ] ],
                 @org.saved_reports.order(:id).pluck(:name, :report_key, :filters)
    assert_equal [ "movements", { "view" => "waste", "date_from" => "2026-11-01" } ], export.reload.slice(:kind, :filters).values
    assert @org.saved_reports.all?(&:valid?)

    FoldReportsIntoSix.new.down
    assert_equal %w[transfers waste locations count_variance accuracy_trend usage usage audit_log], @org.saved_reports.order(:id).pluck(:report_key)
    assert_equal({ "kind" => "unused" }, @org.saved_reports.where(report_key: "usage").order(:id).first.filters)
  end

  # ---- the world --------------------------------------------------------------------------------------------------

  def at(days_ago, &) = travel_to(BASE - days_ago.days, &)

  def build_world
    at(130) do
      @org, @owner_user, @owner = setup_org(name: "Parity Supplies")
      @owner_user.update!(name: "Olive Owner")
      @shop = create_location(@org, name: "Shop")
      @shelf = create_location(@org, name: "Shelf A", parent: @shop)
      @van = create_location(@org, name: "Van")
      @back = create_location(@org, name: "Back room")
      @tools = @org.categories.create!(name: "Tools")
      @fasteners = @org.categories.create!(name: "Fasteners")
      vendor = @org.vendors.create!(name: "Acme")
      @drill = create_item(@org, name: "Drill", sku: "DR-1", cost: "50", min_quantity: 2, category: @tools, vendor:)
      @screws = create_item(@org, name: "Screws", sku: "SC-1", cost: "0.10", min_quantity: 100, category: @fasteners)
      @gloves = create_item(@org, name: "Gloves", cost: "2", min_quantity: 60)
      @tape = create_item(@org, name: "Tape", cost: "5")
      @idle = create_item(@org, name: "Idle widget", cost: "3", category: @tools)
      @free = create_item(@org, name: "Free sample")
      @gone = create_item(@org, name: "Discontinued", cost: "9")
      @org.reorder_levels.create!(item: @screws, location: @van, min_quantity: 200, reorder_quantity: 250)
      @member_user = create_user(name: "Mo Member")
      @member = add_member(@org, @member_user, "member")
      @manager = add_member(@org, create_user(name: "Van Manager"), "manager", locations: [ @van ])
      [ [ @drill, @shelf, 5 ], [ @drill, @van, 2 ], [ @screws, @shelf, 500 ], [ @gloves, @shop, 50 ], [ @gloves, @van, 5 ],
        [ @tape, @van, 10 ], [ @idle, @back, 4 ], [ @free, @back, 3 ], [ @gone, @back, 2 ] ].each { |item, location, quantity| stock!(item, location, quantity, actor: @owner) }
    end
    at(70) { @gone.update!(archived_at: Time.current) }
    at(60) { transfer(@gloves, @shop, @van, 10, by: @member) }
    at(50) { change(@screws, @shelf, -10, "expired") }
    at(45) { change(@gloves, @shop, -4, "usage", by: @member) }
    at(40) { @first_count = complete_count({ [ @drill, @shelf ] => 5, [ @screws, @shelf ] => 480 }, location: @shelf) }
    at(25) { change(@tape, @van, -1, "spilled", by: @manager) }
    at(20) { change(@tape, @van, -1, "loss", by: @manager) }
    at(15) { change(@drill, @shelf, 1, "receipt") }
    at(12) { transfer(@screws, @shelf, @van, 100) }
    at(8) do
      complete_count({ [ @gloves, @shop ] => 36, [ @gloves, @van ] => 16, [ @tape, @van ] => 8, [ @idle, @back ] => 4, [ @drill, @van ] => 1 })
    end
    at(7) { change(@gloves, @shop, -2, "damage") }
    at(5) { change(@gloves, @shop, -5, "usage", by: @member) }
    at(3) { change(@screws, @van, -40, "usage", by: @manager) }
    at(2) { old_pick!(@org, @owner_user, @screws, @shelf, 20) } # pick lists were removed in ADR-071; their history stays
    at(1) do
      AuditEvent.create!(organization: @org, user: @owner_user, action: "item.updated", auditable: @drill, data: { "changes" => { "cost" => [ "40", "50" ] } })
      AuditEvent.create!(organization: @org, user: @member_user, action: "location.updated", auditable: @back, data: { "support_session_id" => 1, "name" => "Back room" })
    end
  end

  def change(item, location, quantity, reason, by: @owner) = post_stock(@org, by, ledger_line(item, location, quantity, reason))

  def transfer(item, from, to, quantity, by: @owner)
    post_stock(@org, by, [ ledger_line(item, from, -quantity, "transfer_out"), ledger_line(item, to, quantity, "transfer_in") ], kind: "transfer")
  end

  # A count of one location (or everything), counted as given, differences adjusted.
  def complete_count(counted, location: nil)
    scope = location ? { scope_kind: "locations", location_ids: [ location.id ] } : { scope_kind: "everything" }
    form = Counts::Create.new(organization: @org, actor: @owner, name: "Count", **scope)
    assert form.save, form.errors.full_messages.to_sentence
    count = form.count
    counted.each do |(item, place), quantity|
      line = count.lines.find_by!(item:, location: place)
      Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: quantity.to_s, mode: "set")
    end
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Analysis.for(count.reload).unresolved.each { |row| Counts::Workflow.resolve!(count:, actor: @owner, line: row.line, resolution: "adjust", note: "Recounted") }
    Counts::Complete.call(count: count.reload, actor: @owner)
  end

  # ---- reading reports ----------------------------------------------------------------------------------------------

  def member(as) = { owner: @owner, manager: @manager, member: @member }.fetch(as)

  def resolve(filters)
    records = { shop: @shop, shelf: @shelf, van: @van, tools: @tools, fasteners: @fasteners, member_user: @member_user, first_count: @first_count }
    filters.transform_values { |v| v.is_a?(Symbol) ? records.fetch(v).id.to_s : v }
  end

  # What a reader sees: column names, rows (without links and transaction numbers, which differ from run to run), the
  # row count, the totals and the period note.
  # A snapshot without the columns LATER lists, so the comparison is about what the old report said.
  def later_columns(snap, which)
    snap.merge("columns" => snap["columns"] - LATER[which].keys,
               "rows" => snap["rows"].map { |row| row.except(*LATER[which].values) })
  end

  def snapshot(report)
    { "columns" => report.visible_columns.map(&:label),
      "rows" => report.rows.map { |row| row.except(:links, :reference).transform_keys(&:to_s).transform_values { |v| plain(v) } },
      "count" => report.count,
      "summary" => report.summary&.transform_values { |(value, type)| [ plain(value), type.to_s ] },
      "period_note" => report.period_note }
  end

  def plain(value)
    case value
    when Numeric then BigDecimal(value.to_s).round(4).to_s("F")
    when Time, ActiveSupport::TimeWithZone then value.utc.iso8601(6)
    when Date then value.iso8601
    else value
    end
  end
end
