require "test_helper"

# Sales imports became a kind of import (ADR-068). Each expectation here was recorded by running the same file
# through the separate sales import (Sales::Parse and Sales::Apply) before it was removed, side by side with the new
# kind on an identical organization: the same lines, the same result for each, the same unmatched rows and the same
# stock movements and approval requests (item, place, lot, change, reason, kind of change, note, who). The Usage and
# Waste reports and the dashboard read those movements, so they see a sales import as they did.
class SalesImportParityTest < ActiveSupport::TestCase
  setup do
    @org, @user, @membership = setup_org(use_case: "apparel")
    @store = create_location(@org, name: "Queen St", kind: "store")
    @king = create_location(@org, name: "King St", kind: "store")
    @back = create_location(@org, name: "Back", parent: @store)
    group = Items::Variants.new(organization: @org, actor: @membership, name: "Classic tee", options: [ { "name" => "Size", "values" => "M, L" }, { "name" => "Colour", "values" => "Black" } ], shared: {})
    group.save or raise group.errors.full_messages.to_sentence
    @cap = create_item(@org, name: "Wool cap", sku: "CAP-1")
    socks = create_item(@org, name: "Socks")
    socks.item_barcodes.create!(organization: @org, value: "0123456789012")
    kg = @org.units.create!(name: "Kilogram", abbreviation: "kg", decimal_places: 2)
    coffee = create_item(@org, name: "Coffee beans", sku: "BEAN", unit: kg)
    cups = create_item(@org, name: "Cups", sku: "CUP")
    cups.item_packs.create!(organization: @org, name: "Case", quantity: 12) # packs don't change what a line takes off
    milk = create_item(@org, name: "Oat milk", sku: "OAT", track_lots: true)
    lots = [ [ "A1", Date.current + 2, 4 ], [ "A2", Date.current + 9, 6 ], [ "A0", nil, 2 ] ].map { |number, expires_on, q| [ milk.lots.create!(organization: @org, number:, expires_on:), q ] }
    create_item(@org, name: "Drill", sku: "DRL", serialized: true)
    create_item(@org, name: "Old hat", sku: "OLD").update!(archived_at: Time.current)
    [ *group.created, @cap, socks, cups ].each { |item| stock!(item, @store, 10) }
    stock!(coffee, @store, 5)
    stock!(@cap, @back, 3)
    lots.each { |lot, q| post_stock(@org, @membership, ledger_line(milk, @store, q, "initial", lot:)) }
  end

  def file(csv, name) = ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new([ "sales", ".csv" ]).tap { |t| t.write(csv); t.rewind }, filename: name, type: "text/csv")

  # Upload, check and take off stock, as the screens do.
  def import(csv, name: "sales.csv", location: @store, user: @user)
    import = Imports::Ingest.call(organization: @org, user:, file: file(csv, name), kind: "sales")
    import.update!(options: import.options.merge("default_location_id" => location&.id))
    Imports::Validate.call(import)
    take_off(import, user:) if import.valid_count.positive?
    import
  end

  def take_off(import, user: @user)
    import.update!(status: "importing", options: import.options.merge("applied_by_id" => user.id))
    Imports::Sales::Apply.call(import)
  end

  def results(import) = Imports::Sales::Lines.new(import.reload).map { |line| [ Item.find(line.item_id).name, Location.find(line.location_id).name, line.quantity.to_s("F"), line.result ] }
  def unmatched(import) = import.rows.where(status: "invalid").map { |r| [ r.row_number, r.parsed["what"], r.parsed["quantity"], r.row_errors.first ] }

  # Movements and requests made after `since`, by name: [item, place, lot, change, reason, kind, note, role].
  def movements(since)
    StockMovement.where(organization: @org).where("id > ?", since).order(:id).map do |m|
      t = m.stock_transaction
      [ m.item.name, m.location.name, m.lot&.number, m.quantity_delta.to_s("F"), m.reason, t.kind, t.note, t.user.membership_for(@org).role.name ]
    end
  end

  def requests = @org.adjustment_requests.order(:id).map { |r| [ r.item.name, r.location.name, r.lot&.number, r.change, r.quantity_change.to_s("F"), r.reason, r.note, r.status ] }

  def recording(&)
    since = StockMovement.maximum(:id).to_i
    yield
    movements(since)
  end

  test "a Square export: every match rule and problem, then trying again" do
    csv = <<~CSV
      Date,Item,Variation,SKU,Barcode,Items Sold,Location
      2026-11-25,Wool cap,Regular,CAP-1,,2,
      2026-11-25,Classic tee,"M, Black",,,3,
      2026-11-26,Socks,,,0123456789012,1,
      2026-11-26,Wool cap,Regular,CAP-1,,1,
      2026-11-26,Wool cap,Regular,CAP-1,,1,King St
      2026-11-26,Mystery hat,,HAT-9,,4,
      2026-11-26,Classic tee,"M, Black",,,(1),
      2026-11-26,Classic tee,"L / Black",,,2,Queen St › Back
      2026-11-26,Wool cap,,cap-1,,1,Queen St › Back
      2026-11-26,Wool cap,,CAP-1,,5,Nowhere
      2026-11-26,Old hat,,OLD,,1,
      2026-11-26,Socks,,,0123456789012,0,
      2026-11-26,Socks,,,0123456789012,,
    CSV
    sale = nil
    taken = recording { sale = import(csv) }
    assert_equal [ [ "Wool cap", "Queen St", "3.0", "applied" ], [ "Classic tee – M / Black", "Queen St", "2.0", "applied" ], [ "Socks", "Queen St", "1.0", "applied" ],
                   [ "Wool cap", "King St", "1.0", "Not enough Wool cap at King St: 0 ea available, 1 ea requested" ],
                   [ "Classic tee – L / Black", "Back", "2.0", "Not enough Classic tee – L / Black at Back: 0 ea available, 2 ea requested" ],
                   [ "Wool cap", "Back", "1.0", "applied" ] ], results(sale)
    assert_equal [ [ 7, "Mystery hat · HAT-9", "4.0", "No item matches" ], [ 11, "Wool cap · CAP-1", "5.0", "No place called “Nowhere”" ], [ 12, "Old hat · OLD", "1.0", "No item matches" ] ], unmatched(sale)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-3.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Classic tee – M / Black", "Queen St", nil, "-2.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Socks", "Queen St", nil, "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Wool cap", "Back", nil, "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], taken
    assert_equal({ "first_date" => "2026-11-25", "last_date" => "2026-11-26" }, sale.totals)

    stock!(@cap, @king, 5)
    retried = recording { take_off(sale) }
    assert_equal %w[applied applied applied applied] + [ "Not enough Classic tee – L / Black at Back: 0 ea available, 2 ea requested", "applied" ], results(sale).map(&:last)
    assert_equal [ [ "Wool cap", "King St", nil, "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], retried, "only the line that failed"
  end

  test "Shopify net quantities, a unit with decimals, packs and serial numbers" do
    sale = nil
    taken = recording { sale = import("Product title,Product variant title,Product variant SKU,Net items sold\nWool cap,Default Title,CAP-1,2\nCoffee beans,,BEAN,1.25\nCups,,CUP,2\nOat milk,,OAT,5\nDrill,,DRL,1\nSocks,,,3\n") }
    assert_equal [ "applied", "applied", "applied", "Not enough Oat milk at Queen St: 4 ea available, 5 ea requested", "Has serial numbers: update it on the item's page", "applied" ], results(sale).map(&:last)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-2.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Coffee beans", "Queen St", nil, "-1.25", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Cups", "Queen St", nil, "-2.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Socks", "Queen St", nil, "-3.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], taken
  end

  test "lots: the one that expires first; returns go back in" do
    sale = nil
    taken = recording { sale = import("SKU,Qty,Store\nOAT,5,Queen St\nOAT,-3,Queen St\nOAT,-1,Queen St\nCUP,1,Queen St\nCUP,-4,Queen St\nOAT,1,King St\nCAP-1,1.5,Queen St\n") }
    assert_equal [ [ "Oat milk", "Queen St", "1.0", "applied" ], [ "Cups", "Queen St", "-3.0", "applied" ], [ "Oat milk", "King St", "1.0", "No lot of it at King St" ],
                   [ "Wool cap", "Queen St", "1.5", "Wool cap is counted in whole numbers" ] ], results(sale)
    assert_equal [ [ "Oat milk", "Queen St", "A1", "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Cups", "Queen St", nil, "3.0", "return", "adjustment", "Sales: sales.csv", "Owner" ] ], taken
  end

  test "a lot's returns go back to the lot that expires first" do
    assert_equal [ [ "Oat milk", "Queen St", "A1", "2.0", "return", "adjustment", "Sales: sales.csv", "Owner" ] ], recording { import("SKU,Qty\nOAT,-2\n") }
  end

  test "amounts the item's unit doesn't allow, and more than is there" do
    sale = nil
    taken = recording { sale = import("SKU,Quantity sold\nBEAN,1.255\nBEAN,0.5\nCUP,13\n") }
    assert_equal [ [ "Coffee beans", "Queen St", "1.755", "Coffee beans allows up to 2 decimal places" ],
                   [ "Cups", "Queen St", "13.0", "Not enough Cups at Queen St: 10 ea available, 13 ea requested" ] ], results(sale)
    assert_empty taken
  end

  test "rows without a place of their own, when no Sold at is chosen" do
    sale = nil
    taken = recording { sale = import("Item,Qty,Location\nWool cap,2,\nWool cap,1,Queen St\nWool cap,1,queen st › back\nCups,1,King St\n", location: nil) }
    assert_equal [ [ 2, "Wool cap", "2.0", "Choose where these were sold" ] ], unmatched(sale)
    assert_equal [ "applied", "applied", "Not enough Cups at King St: 0 ea available, 1 ea requested" ], results(sale).map(&:last)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Wool cap", "Back", nil, "-1.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], taken
  end

  test "accounting numbers, where going below zero is allowed" do
    @org.update!(allow_negative_stock: true)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-1000.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Cups", "Queen St", nil, "2.0", "return", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Socks", "Queen St", nil, "-3.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], recording { import("Item,Qty\nWool cap,\"1,000\"\nCups,(2)\nSocks,$3.00\n") }
  end

  test "more than is there, where going below zero is allowed" do
    @org.update!(allow_negative_stock: true)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-25.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ],
                   [ "Oat milk", "Queen St", "A1", "-30.0", "usage", "adjustment", "Sales: sales.csv", "Owner" ] ], recording { import("SKU,Qty\nCAP-1,25\nOAT,30\n") }
  end

  test "approvals: waiting lines become requests, under the threshold they apply" do
    @org.update!(require_adjustment_approval: true)
    clerk = create_user
    @org.memberships.create!(user: clerk, role: @org.roles.create!(name: "Sales clerk", permissions: %w[data.import stock.adjust]))
    sale = nil
    taken = recording { sale = import("SKU,Qty\nCAP-1,2\nCUP,20\nOAT,1\n", user: clerk) }
    assert_equal [ "pending", "Not enough Cups at Queen St: 10 ea available, 20 ea requested", "pending" ], results(sale).map(&:last)
    assert_empty taken
    assert_equal [ [ "Wool cap", "Queen St", nil, "remove", "-2.0", "usage", "Sales: sales.csv", "pending" ],
                   [ "Oat milk", "Queen St", "A1", "remove", "-1.0", "usage", "Sales: sales.csv", "pending" ] ], requests

    @org.update!(adjustment_approval_threshold: 5)
    taken = recording { sale = import("SKU,Qty\nCAP-1,2\nCUP,8\n", user: clerk) }
    assert_equal %w[applied pending], results(sale).map(&:last)
    assert_equal [ [ "Wool cap", "Queen St", nil, "-2.0", "usage", "adjustment", "Sales: sales.csv", "Sales clerk" ] ], taken
    assert_equal [ "Cups", "Queen St", nil, "remove", "-8.0", "usage", "Sales: sales.csv", "pending" ], requests.last
  end

  test "the same file again takes off only what the first didn't; a different file is its own sale" do
    csv = "Item,SKU,Qty\nWool cap,CAP-1,2\nRain hat,HAT-9,3\n"
    first = import(csv, name: "s.csv")
    stock!(create_item(@org, name: "Rain hat", sku: "HAT-9"), @store, 5)
    second = third = other = nil
    taken = recording do
      second = import(csv, name: "s.csv")
      third = import(csv, name: "s.csv")
      other = import("Item,SKU,Qty\nWool cap,CAP-1,1\n", name: "o.csv")
    end
    assert_equal %w[earlier applied], results(second).map(&:last)
    assert_equal %w[earlier earlier], results(third).map(&:last)
    assert_equal %w[applied], results(other).map(&:last)
    assert_equal [ [ "Rain hat", "Queen St", nil, "-3.0", "usage", "adjustment", "Sales: s.csv", "Owner" ],
                   [ "Wool cap", "Queen St", nil, "-1.0", "usage", "adjustment", "Sales: o.csv", "Owner" ] ], taken
    assert_equal first, Imports::Sales::Lines.new(third).taken_by(Imports::Sales::Lines.new(third).first)
  end

  test "files with nothing to take off" do
    sale = import("Item,Qty\nNothing we sell,3\n")
    assert_equal "validated", sale.status
    assert_empty results(sale)
    assert_equal [ [ 2, "Nothing we sell", "3.0", "No item matches" ] ], unmatched(sale)
    sale = import("Item,Qty\nWool cap,0\n")
    assert_empty results(sale)
    assert_empty unmatched(sale)
    assert_equal 0, StockMovement.where(organization: @org, reason: "usage").count
  end
end
