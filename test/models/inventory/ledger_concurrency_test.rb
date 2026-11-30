require "test_helper"

# Exercises the ledger from several real database connections at once.
# Transactional tests are disabled so each thread commits independently.
class Inventory::LedgerConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    @org, @user, @owner = setup_org
    @location = create_location(@org, name: "Main")
    @item = create_item(@org, name: "Widget")
    stock!(@item, @location, 10)
  end

  teardown do
    @org&.purge!
    User.where(id: @user&.id).delete_all
  end

  def in_threads(count)
    ready = Queue.new
    go = Queue.new
    threads = Array.new(count) do |i|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          go.pop
          yield i
        end
      end
    end
    count.times { ready.pop }
    count.times { go << true }
    threads.map(&:value)
  end

  test "concurrent removals never oversell and never lose updates" do
    item = Item.find(@item.id)
    location = Location.find(@location.id)
    owner = Membership.find(@owner.id)

    results = in_threads(8) do
      post_stock(@org, owner, ledger_line(item, location, -2, "usage"))
      :ok
    rescue Inventory::Ledger::InsufficientStock
      :insufficient
    end

    assert_equal 5, results.count(:ok)
    assert_equal 3, results.count(:insufficient)
    assert_equal 0, level(@item, @location)
    assert_equal 0, @item.reload.quantity_on_hand
    assert Inventory::Verifier.new(@org).run.ok?
  end

  test "concurrent duplicate submissions with one idempotency key apply once" do
    item = Item.find(@item.id)
    location = Location.find(@location.id)
    owner = Membership.find(@owner.id)

    results = in_threads(6) do
      post_stock(@org, owner, ledger_line(item, location, 5), key: "double-click").stock_transaction.id
    end

    assert_equal 1, results.uniq.size
    assert_equal 15, level(@item, @location)
    assert_equal 1, StockTransaction.where(organization: @org, idempotency_key: "double-click").count
  end

  test "opposing transfers between two locations do not deadlock" do
    other = create_location(@org, name: "Other")
    stock!(@item, other, 10)
    item = Item.find(@item.id)
    a = Location.find(@location.id)
    b = Location.find(other.id)
    owner = Membership.find(@owner.id)

    in_threads(8) do |i|
      from, to = i.even? ? [ a, b ] : [ b, a ]
      post_stock(@org, owner, [ ledger_line(item, from, -1, "transfer_out"), ledger_line(item, to, 1, "transfer_in") ], kind: "transfer")
    end

    assert_equal 20, @item.reload.quantity_on_hand
    assert_equal 20, level(@item, a) + level(@item, b)
    assert Inventory::Verifier.new(@org).run.ok?
  end
end
