require "application_system_test_case"

# Lending things out and taking them back with no connection (ADR-053): checking out is drawn from what the device
# keeps, checking in uses the kept check-in page, both wait on the device, count in what it shows, and are applied
# once the connection is back.
class OfflineCheckoutsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @org.update!(features: @org.features | %w[checkouts])
    @shop = create_location(@org, name: "Shop")
    @drill = create_item(@org, name: "Drill")
    @ladder = create_item(@org, name: "Ladder")
    stock!(@drill, @shop, 3, actor: @owner)
    stock!(@ladder, @shop, 1, actor: @owner)
    @sam = @org.people.create!(name: "Sam Rivera")
    @out = Checkouts::CheckOut.new(quantity: "1", due_at: 2.days.from_now).tap do |f|
      f.assign_attributes(organization: @org, actor: @owner, item: @ladder, location: @shop, person: @sam, idempotency_key: SecureRandom.uuid)
      f.save or raise f.errors.full_messages.to_sentence
    end.checkout
    sign_in_as @user
  end

  def level(item) = StockLevel.where(item:, location: @shop).sum(:quantity).to_i

  test "lending a drill and taking a ladder back offline, applied once the connection is back" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Drill Ladder], screens: %w[/checkouts /checkouts/new])
    visit in_org(@org, "/checkouts")
    path = in_org(@org, "/checkouts/#{@out.id}/returns/new")
    Timeout.timeout(10) do
      sleep 0.1 until page.evaluate_async_script("caches.open('pages-v1').then(c => c.keys()).then(k => arguments[1](k.some(r => new URL(r.url).pathname === arguments[0])))", path)
    end
    go_offline

    page.execute_script("location.assign('#{in_org(@org, "/checkouts/new")}')")
    assert_selector "h1", text: "Check out"
    fill_in "Find an item", with: "Drill"
    click_on "Drill"
    select "Sam Rivera", from: "Who's taking it"
    fill_in "Quantity", with: "2"
    click_on "Check out"
    assert_text "Saved on this device: checked out 2 ea of Drill to Sam Rivera."
    assert_empty axe_violations, "checking out offline"

    page.execute_script("location.assign('#{path}')")
    click_on "Check in"
    assert_text "Saved on this device: checked Ladder in from Sam Rivera."
    assert_text "2 changes waiting to send"

    go_online
    Timeout.timeout(15) { sleep 0.2 until level(@drill) == 1 && @out.reload.status == "returned" }
    assert_equal [ "Sam Rivera", 2 ], @org.checkouts.where(item: @drill).sole.then { |c| [ c.person.name, c.quantity.to_i ] }
    assert_equal 1, level(@ladder)
  end
end
