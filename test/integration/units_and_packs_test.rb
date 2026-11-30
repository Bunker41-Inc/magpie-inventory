require "test_helper"

# Units of measure (what stock is counted in) and packs (how an item comes
# packaged) are different things; the screens say which is which.
class UnitsAndPacksTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    @each = @org.units.create!(name: "Each", abbreviation: "ea", decimal_places: 0)
    @bag = @org.units.create!(name: "Bag", abbreviation: "bag", decimal_places: 0)
    sign_in @user
  end

  def o = "/o/#{@org.slug}"

  test "Counted in offers one Each, already chosen, and says what a unit is" do
    get "#{o}/items/new"
    assert_select "select#item_unit_id option", count: 2
    assert_select "select#item_unit_id option[value='']", count: 0, message: "no second Each"
    assert_select "select#item_unit_id option[selected][value=?]", @each.id.to_s
    assert_select "#unit-hint", /single thing you'd count.*packs/m

    item = create_item(@org, name: "Gloves")
    get "#{o}/items/#{item.id}/edit"
    assert_select "select#item_unit_id option[selected][value=?]", @each.id.to_s, { count: 1 }, "no unit is each, not the first unit (Bag)"

    @each.destroy!
    get "#{o}/items/new"
    assert_select "select#item_unit_id option[value='']", "Each (ea)", "without an Each unit, no unit is each"
  end

  test "Settings names the page for what it is" do
    get "#{o}/settings/units"
    assert_select "title", "Units of measure · Magpie"
    assert_select "nav[aria-label=Settings] a", text: "Units of measure"
    assert_select "p", /Cases or boxes an item comes in aren't units/
  end

  test "new organizations don't get a Box unit, and the sample data shows a pack" do
    org = Organizations::Setup.call(user: @user, name: "Rivera Plumbing", use_case: "tools_equipment")
    assert_not org.units.exists?(name: "Box")

    Organizations::SampleData.new(@user).populate(org)
    gloves = org.items.find_by!(name: "Work gloves (L)")
    assert_equal [ "ea", [ [ "Pack", 12, true ] ] ], [ gloves.unit_label, gloves.item_packs.map { |p| [ p.name, p.quantity.to_i, p.for_ordering ] } ]
    assert_equal "box", org.items.find_by!(name: "Drywall screws #8 1-5/8\"").unit_label, "screws are tracked by the box"
  end
end
