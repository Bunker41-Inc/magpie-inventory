require "test_helper"

# Export everything (Reports::FullExport) leaves out what the person asking
# can't see in the app: costs without "see costs", and places outside theirs.
class FullExportTest < ActiveSupport::TestCase
  setup do
    @org, = setup_org
    @shop, @van = create_location(@org, name: "Shop"), create_location(@org, name: "Van")
    @drill = create_item(@org, name: "Drill", cost: 120, price: 199)
    stock!(@drill, @shop, 5)
    stock!(@drill, @van, 2)
  end

  test "everything for someone who can see costs and every place" do
    sheets = workbook(add_member(@org, nil, "manager"))
    items = sheets["Items"]
    assert_includes items.first, "Cost"
    assert_equal [ 7.0, 120.0, 199.0 ], items[1].values_at(items.first.index("Quantity"), items.first.index("Cost"), items.first.index("Price"))
    assert_equal %w[Shop Van], sheets["Stock"].drop(1).map { |r| r[2] }.sort
  end

  test "no cost column without permission to see costs; price still shows, as it does in the app" do
    role = @org.roles.create!(name: "Exporter", permissions: %w[data.export])
    items = workbook(add_member(@org, nil, role.key))["Items"]
    assert_not_includes items.first, "Cost"
    assert_equal 199.0, items[1][items.first.index("Price")]
    assert_not_includes items[1], 120.0
  end

  test "someone kept to one place gets only that place's stock, minimums, serials, places and history" do
    @drill.reorder_levels.create!(organization: @org, location: @van, min_quantity: 1)
    sheets = workbook(add_member(@org, nil, "manager", locations: [ @shop ]))
    items = sheets["Items"]
    assert_equal 5.0, items[1][items.first.index("Quantity")]
    assert_equal [ "Shop" ], sheets["Stock"].drop(1).map { |r| r[2] }
    assert_equal [ "Shop" ], sheets["Locations"].drop(1).map(&:first)
    assert_equal [ "Shop" ], sheets["Movements"].drop(1).map { |r| r[2] }.uniq
    assert_equal 1, sheets["Minimums by location"].size
  end

  private

  def workbook(membership)
    file = Tempfile.new([ "export", ".xlsx" ], binmode: true)
    file.write(Reports::FullExport.new(@org, membership:).xlsx)
    file.flush
    book = Roo::Excelx.new(file.path)
    book.sheets.to_h { |name| [ name, book.sheet(name).to_a ] }
  ensure
    file&.close!
  end
end
