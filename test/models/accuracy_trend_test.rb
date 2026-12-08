require "test_helper"

# Accuracy trend (Reports::AccuracyTrend): per site or top-level category, per
# month or week, from the line results kept at completion.
class AccuracyTrendTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(time_zone: "America/Toronto")
    @shop = create_location(@org, name: "Shop")
    @shelf = create_location(@org, name: "Shelf A", parent: @shop)
    @van = create_location(@org, name: "Van")
    @tools = @org.categories.create!(name: "Tools")
    @drill = create_item(@org, name: "Drill", category: @org.categories.create!(name: "Drills", parent: @tools))
    @screws = create_item(@org, name: "Screws")
    [ [ @drill, @shelf ], [ @screws, @shelf ], [ @drill, @van ], [ @screws, @van ] ].each { |item, location| stock!(item, location, 10, actor: @owner) }
  end

  # Completes a count of everything (counted = { [item, location] => quantity })
  # and dates its completion.
  def complete(counted, completed_at:)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", name: "Count")
    assert form.save, form.errors.full_messages.to_sentence
    count = form.count
    counted.each do |(item, location), quantity|
      line = count.lines.find_by!(item:, location:)
      Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: quantity.to_s, mode: "set")
    end
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Analysis.for(count.reload).unresolved.each { |row| Counts::Workflow.resolve!(count:, actor: @owner, line: row.line, resolution: "adjust", note: "Recounted") }
    Counts::Complete.call(count: count.reload, actor: @owner)
    count.update_columns(completed_at:)
  end

  def report(**filters) = Reports::AccuracyTrend.new(organization: @org, membership: @owner, filters:)

  test "accuracy for each site, month by month, with the change; inside a site, its locations" do
    travel_to Time.zone.parse("2026-11-20 15:00") do
      # September: the shop is half right, the van all wrong.
      complete({ [ @drill, @shelf ] => 10, [ @screws, @shelf ] => 9, [ @drill, @van ] => 8, [ @screws, @van ] => 7 }, completed_at: Time.zone.parse("2026-09-10 15:00"))
      # November (1 Nov 02:00 UTC is still October in Toronto): everything right.
      complete({ [ @drill, @shelf ] => 10, [ @screws, @shelf ] => 9, [ @drill, @van ] => 8 }, completed_at: Time.zone.parse("2026-11-01 02:00"))
      complete({ [ @drill, @shelf ] => 10 }, completed_at: Time.zone.parse("2026-11-12 15:00"))

      r = report
      assert_equal [ "Site", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Lines counted", "Overall", "Change" ], r.columns.map(&:label)
      rows = r.rows.map { |row| row.values_at(:group, :"p2026-09-01", :"p2026-10-01", :"p2026-11-01", :counted, :accuracy, :change) }
      assert_equal [ [ "All", 25.0, 100.0, 100.0, 8, 62.5, "+75 pts" ],
                     [ "Shop", 50.0, 100.0, 100.0, 5, 80.0, "+50 pts" ],
                     [ "Van", 0.0, 100.0, nil, 3, 33.3, "+100 pts" ] ], rows
      assert_equal({ "Overall accuracy" => [ 62.5, :percent ], "Lines counted" => [ 8, :integer ] }, r.summary)

      inside = report(location_id: @shop.id)
      assert_equal [ "Shelf A" ], inside.rows.map { |row| row[:group] }, "the shop's insides; the shop itself has no lines"
      assert_equal [ "Shop", "Van" ], Reports::AccuracyTrend.new(organization: @org, membership: add_member(@org, nil, "manager", locations: [ @shop, @van ]), filters: {}).rows.map { |row| row[:group] }.last(2)
      assert_equal [ "Van" ], Reports::AccuracyTrend.new(organization: @org, membership: add_member(@org, nil, "manager", locations: [ @van ]), filters: {}).rows.map { |row| row[:group] }
    end
  end

  test "by category, by week, and nothing to show" do
    travel_to Time.zone.parse("2026-11-20 15:00") do
      assert_empty report.rows
      assert_nil report.summary
      complete({ [ @drill, @shelf ] => 10, [ @screws, @shelf ] => 1 }, completed_at: Time.zone.parse("2026-11-17 15:00"))

      weekly = report(kind: "category", status: "week")
      assert_equal 12, weekly.periods.size
      assert_equal "Nov 16", weekly.columns[-4].label
      assert_equal [ [ "All", 50.0 ], [ "Tools", 100.0 ], [ "No category", 0.0 ] ], weekly.rows.map { |row| [ row[:group], row[:"p2026-11-16"] ] }
      assert_equal [ "Tools" ], report(kind: "category", category_id: @tools.id).rows.map { |row| row[:group] }

      dated = report(date_from: "2026-01-01", date_to: "2026-03-31")
      assert_equal %w[Jan Feb Mar], dated.columns[1..3].map(&:label)
      assert_empty dated.rows
    end
  end
end
