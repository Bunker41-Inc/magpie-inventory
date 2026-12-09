require "application_system_test_case"

# Fewer taps (ADR-080) in the browser: the usual amount and who usually takes a tool, online and offline, and the
# shopping list's ticks kept on the phone.
class FewerTapsSystemTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @me = setup_org(use_case: "trades")
    @shop = create_location(@org, name: "Shop")
    @tape = create_item(@org, name: "Tape")
    @gloves = create_item(@org, name: "Gloves")
    stock!(@tape, @shop, 40, actor: @me)
    stock!(@gloves, @shop, 40, actor: @me)
    sign_in_as @user
  end

  def open_offline(path) = page.execute_script("location.assign('#{in_org(@org, path)}')")

  def choose_item(name)
    fill_in "Find an item", with: name
    click_on name
  end

  def check_out(item, holder)
    Checkouts::CheckOut.new(quantity: "1").tap do |form|
      form.assign_attributes(organization: @org, actor: @me, item:, location: @shop, idempotency_key: SecureRandom.uuid, **holder)
      form.save or raise form.errors.full_messages.to_sentence
    end
  end

  test "offline, Use and Damaged or lost start at your usual amount and say so" do
    2.times { post_stock(@org, @me, ledger_line(@tape, @shop, -4, "usage")) }
    reason = @org.write_off_reasons.first
    2.times { post_stock(@org, @me, ledger_line(@gloves, @shop, -2, reason)) }
    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/use /waste])
    go_offline

    open_offline("/use")
    choose_item "Tape"
    assert_field "Quantity", with: "4"
    hint = find("p.hint", text: "Your usual: 4 ea")
    assert_includes find_field("Quantity")["aria-describedby"].split, hint[:id]
    assert_empty axe_violations, "Use offline with the usual amount"

    open_offline("/use")
    choose_item "Gloves"
    assert_field "Quantity", with: "1"
    assert_no_text "Your usual"

    open_offline("/waste")
    choose_item "Gloves"
    assert_field "Quantity", with: "2"
    assert_text "Your usual: 2 ea"
  end

  test "Check out offers who usually takes the tool, online and offline, and says so when you choose yourself" do
    @org.update!(features: @org.features | %w[checkouts])
    sam, ana = [ "Sam Rivera", "Ana Silva" ].map { |name| @org.people.create!(name:) }
    2.times { check_out(@tape, person: sam) }
    check_out(@tape, person: ana)

    visit in_org(@org, "/checkouts/new?item_id=#{@tape.id}")
    within("[role=group][aria-labelledby=usual-holders]") do
      assert_equal [ "Sam Rivera", "Ana Silva" ], all("button").map(&:text)
      click_on "Ana Silva"
      assert_selector "button[aria-pressed=true]", text: "Ana Silva"
    end
    assert_select "Who's taking it", selected: "Ana Silva"
    assert_no_text "That's you"
    select @user.name, from: "Who's taking it"
    assert_text "That's you. If someone else is taking it, choose them instead."
    assert_no_selector "[aria-labelledby=usual-holders] button[aria-pressed=true]"
    assert_empty axe_violations, "Check out choosing yourself"
    within("[aria-labelledby=usual-holders]") { click_on "Sam Rivera" }
    assert_no_text "That's you"
    click_on "Check out"
    assert_text "Checked out"
    assert_equal "Sam Rivera", @org.checkouts.order(:id).last.person.name

    visit in_org(@org, "/items")
    wait_for_device_copy(items: %w[Gloves Tape], screens: %w[/checkouts/new])
    go_offline
    open_offline("/checkouts/new")
    choose_item "Tape"
    assert_select "Who's taking it", selected: "Choose who"
    within(find("span", text: "Usually").find(:xpath, "..")) do
      assert_equal [ "Sam Rivera", "Ana Silva" ], all("button").map(&:text)
      click_on "Ana Silva"
    end
    assert_select "Who's taking it", selected: "Ana Silva"
    select "#{@user.name} (team)", from: "Who's taking it"
    assert_text "That's you. If someone else is taking it, choose them instead."
    assert_empty axe_violations, "Check out offline choosing yourself"
  end

  test "the shopping list keeps its ticks on the phone, and forgets them once what was bought is added" do
    @org.update!(use_case: "cafe", features: @org.features - %w[purchasing])
    milk = create_item(@org, name: "Milk 2L", vendor: @org.vendors.create!(name: "Costco"), min_quantity: 6, reorder_quantity: 12)
    create_item(@org, name: "Oat milk", min_quantity: 4)
    create_item(@org, name: "Cream 1L", min_quantity: 2, track_lots: true) # with its lot number and expiry fields
    stock!(milk, @shop, 2, actor: @me)

    visit in_org(@org, "/shopping-list")
    assert_selector "h1", text: "Shopping list"
    assert_empty axe_violations, "the shopping list"
    check "Milk 2L"
    assert_button "Add what I bought (1)"

    visit current_path
    assert_checked_field "Milk 2L"
    assert_unchecked_field "Oat milk"
    click_on "Add what I bought (1)"
    assert_text "Added 12 ea Milk 2L."
    assert_equal 14, StockLevel.where(item: milk).sum(:quantity).to_i
    assert_unchecked_field "Oat milk"
    assert_nil page.evaluate_script("localStorage.getItem('magpie.shopping:#{@user.id}:#{@org.slug}')")
  end
end
