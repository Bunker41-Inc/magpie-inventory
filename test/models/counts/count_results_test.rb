require "test_helper"

class CountResultsTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
  end

  def item(name, cost, stock)
    create_item(@org, name:, cost:).tap { |i| stock!(i, @shelf, stock, actor: @owner) }
  end

  def start(**attrs)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", **attrs)
    assert form.save, form.errors.full_messages.to_sentence
    form.count
  end

  def count_line(count, item, quantity)
    line = count.lines.find_by!(item:)
    Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: quantity.to_s, mode: "set")
    line
  end

  test "completion records accuracy and what the count changed" do
    right = item("Right", 10, 10)
    short = item("Short", 5, 4)
    miscounted = item("Miscounted", nil, 2)
    missed = item("Missed", 1, 3)
    count = start
    count_line(count, right, 10)
    short_line = count_line(count, short, 3)
    wrong_line = count_line(count, miscounted, 5)
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Workflow.resolve!(count:, actor: @owner, line: short_line, resolution: "adjust", note: "One used")
    Counts::Workflow.resolve!(count:, actor: @owner, line: wrong_line, resolution: "keep", note: "Counted the wrong bin")
    Counts::Complete.call(count: count.reload, actor: @owner, uncounted_policy: "zero")
    count.reload

    assert_equal 3, count.counted_lines_count
    assert_equal 2, count.matched_lines_count, "right + the line where the book was kept"
    assert_equal 66.7, count.accuracy_percent
    assert_equal 2, count.adjusted_lines_count, "the short line and the uncounted line zeroed"
    assert_equal BigDecimal("-8"), count.net_adjustment_value # -1 × 5 + -3 × 1
    assert_equal BigDecimal("8"), count.gross_adjustment_value
    assert_equal 0, level(missed, @shelf)

    lines = -> { count.lines.joins(:item).order("items.name").pluck("items.name", :matched) }
    assert_equal [ [ "Miscounted", true ], [ "Missed", nil ], [ "Right", true ], [ "Short", false ] ], lines.call, "each counted line's result is kept"

    stored = count.slice(:matched_lines_count, :adjusted_lines_count, :net_adjustment_value, :gross_adjustment_value)
    count.update_columns(matched_lines_count: nil, adjusted_lines_count: nil, net_adjustment_value: nil, gross_adjustment_value: nil)
    count.lines.update_all(matched: nil)
    Counts::Results.backfill!(count)
    assert_equal stored, count.reload.slice(*stored.keys), "the backfill for older counts agrees"
    assert_equal [ [ "Miscounted", true ], [ "Missed", nil ], [ "Right", true ], [ "Short", false ] ], lines.call, "and restores line results"
  end

  test "differences within the tolerance count as accurate" do
    @org.update!(count_variance_tolerance: 1)
    bolts = item("Bolts", 1, 20)
    count = start
    count_line(count, bolts, 19)
    Counts::Workflow.submit!(count:, actor: @owner)
    Counts::Complete.call(count: count.reload, actor: @owner)
    assert_equal 100.0, count.reload.accuracy_percent
    assert_equal 1, count.adjusted_lines_count, "stock is still corrected"
  end

  test "counting what hasn't been counted lately" do
    counted = item("Counted", 1, 5)
    never = item("Never counted", 1, 5)
    first = start(scope_kind: "items", item_ids: [ counted.id ])
    count_line(first, counted, 5)
    Counts::Workflow.submit!(count: first, actor: @owner)
    Counts::Complete.call(count: first.reload, actor: @owner)

    assert_equal [ never.id ], StockCount.stale_levels(@org, 90).pluck(:item_id)
    stale = start(scope_kind: "not_counted", not_counted_days: 90)
    assert_equal [ never.id ], stale.lines.pluck(:item_id)
    assert_match "not counted in 90 days", stale.scope_description

    travel 91.days do
      assert_equal [ counted.id, never.id ].sort, StockCount.stale_levels(@org, 90).pluck(:item_id).sort
    end
    assert_not Counts::Create.new(organization: @org, actor: @owner, scope_kind: "not_counted", not_counted_days: 0).valid?
  end
end
