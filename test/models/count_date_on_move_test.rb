require "test_helper"

# Moving freshly counted stock to a new place doesn't make it "never counted"
# (Counts::Freshness goes by each item's least recently counted place).
class CountDateOnMoveTest < ActiveSupport::TestCase
  setup do
    @org, _, @owner = setup_org
    @dry = create_location(@org, name: "Dry storage")
    @bar = create_location(@org, name: "Bar")
    @cups = create_item(@org, name: "To-go containers")
    stock!(@cups, @dry, 500, actor: @owner)
  end

  def move(quantity, to: @bar)
    Inventory::Transfer.new(organization: @org, actor: @owner, item: @cups, from_location: @dry, to_location: to, quantity: quantity.to_s,
                            idempotency_key: SecureRandom.uuid).tap { |t| assert t.save, t.errors.full_messages.to_sentence }
  end

  def counted_at(location) = @cups.stock_levels.find_by(location:)&.last_counted_at

  test "stock moved to a place that held none keeps the date it was counted" do
    counted = 2.days.ago.change(usec: 0)
    StockLevel.where(item: @cups, location: @dry).update_all(last_counted_at: counted) # read-only model: the ledger owns it
    move(100)
    assert_equal counted, counted_at(@bar)
    assert_equal 0, Counts::Freshness.new(@org).counts["never"]
  end

  test "uncounted stock passes nothing on, and a place with its own uncounted stock stays uncounted" do
    move(100)
    assert_nil counted_at(@bar)

    StockLevel.where(item: @cups, location: @dry).update_all(last_counted_at: 1.day.ago)
    move(50)
    assert_nil counted_at(@bar), "the bar already held stock nobody had counted"
  end
end
