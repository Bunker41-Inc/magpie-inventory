require "application_system_test_case"

# Everyday stock work in the browser (ADR-075): "Only 4 ea here" as the amount is typed, Use saying what Save will do
# when something's brought back, what was typed kept when the place changes, a whole expired lot to throw out, and
# Check out found by typing.
class EverydayStockWorkTest < ApplicationSystemTestCase
  include AccessibilityAudit

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[checkouts lots])
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van 2", kind: "vehicle")
    @tape = create_item(@org, name: "Tape")
    clerk = add_member(@org, nil, "owner")
    stock!(@tape, @shop, 36, actor: clerk)
    stock!(@tape, @van, 4, actor: clerk)
    sign_in_as @user
  end

  test "Use says how much is there as the amount is typed, and what Save does when it's brought back" do
    visit in_org(@org, "/use?item_id=#{@tape.id}")
    select "Van 2 · 4 ea", from: "From where?"
    fill_in "How much? (ea)", with: "6"
    assert_selector "#use-quantity-short", text: "Only 4 ea here"
    assert_empty axe_violations, "Use with too many for the place"
    click_on "Save"
    assert_no_text "Used 6 ea", wait: 1
    assert_equal 4, level(@tape, @van), "not saved while there isn't that much"

    select "Shop · 36 ea", from: "From where?"
    assert_no_selector "#use-quantity-short", visible: true

    check "Brought back unused"
    assert_selector "label", text: "Back to where?"
    fill_in "How much? (ea)", with: "2"
    assert_button "Put back 2 ea"
    click_on "Put back 2 ea"
    assert_text "2 ea of Tape brought back to Shop."
    assert_equal 38, level(@tape, @shop)
  end

  test "changing the place keeps what was typed" do
    oil = create_item(@org, name: "Oil", track_lots: true)
    lot = oil.lots.create!(organization: @org, number: "L1")
    post_stock(@org, @owner, [ ledger_line(oil, @shop, 5, "receipt", lot:), ledger_line(oil, @van, 3, "receipt", lot:) ])
    visit in_org(@org, "/use?item_id=#{oil.id}")
    fill_in "How much? (ea)", with: "2"
    fill_in "Anything to add?", with: "Bay 3"
    select "Van 2 · 3 ea", from: "From where?"
    assert_current_path(/location_id=#{@van.id}/)
    assert_field "How much? (ea)", with: "2"
    assert_field "Anything to add?", with: "Bay 3"
  end

  test "throwing out an expired lot starts at all of it" do
    milk = create_item(@org, name: "Oat milk", track_expiry: true)
    old = milk.lots.create!(organization: @org, number: "B13", expires_on: @org.zone.today - 1)
    fresh = milk.lots.create!(organization: @org, number: "B14", expires_on: @org.zone.today + 10)
    post_stock(@org, @owner, [ ledger_line(milk, @shop, 6, "receipt", lot: old), ledger_line(milk, @shop, 12, "receipt", lot: fresh) ])
    visit in_org(@org, "/waste?item_id=#{milk.id}&location_id=#{@shop.id}&lot_id=#{fresh.id}")
    assert_field "quantity", with: "1"
    # The page shows 1 before its script starts, and a lot chosen before then changes nothing.
    wait_for_controller "place-stock"
    select "B13", from: "Which lot?"
    assert_field "quantity", with: "6"
    select "B14", from: "Which lot?"
    assert_field "quantity", with: "1"
    find("label", text: "Expired").click
    assert_field "quantity", with: "12"
    fill_in "quantity", with: "3"
    select "B13", from: "Which lot?"
    assert_field "quantity", with: "3" # what was typed stays
  end

  test "Check out finds tools by typing, and says when nothing matches" do
    drill = create_item(@org, name: "Hammer drill", item_type: "equipment")
    stock!(drill, @shop, 2, actor: @owner)
    visit in_org(@org, "/checkouts/new")
    find("input[type=search]").fill_in with: "hammer"
    assert_link "Hammer drill"
    find("input[type=search]").fill_in with: "zzqx"
    assert_text "No items match “zzqx”."
    assert_no_link "Hammer drill"
  end

  private

  def wait_for_controller(name)
    script = "!!window.Stimulus?.getControllerForElementAndIdentifier(document.querySelector(\"[data-controller~='#{name}']\"), '#{name}')"
    page.document.synchronize { raise Capybara::ExpectationNotMet, "#{name} not started" unless page.evaluate_script(script) }
  end
end
