require "application_system_test_case"

# Undo in the toast (ADR-076) and using a kit with a place for each line, in the browser.
class UndoAndKitsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork

  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @van = create_location(@org, name: "Van 2", kind: "vehicle")
    @gloves = create_item(@org, name: "Gloves")
    @tape = create_item(@org, name: "Tape")
    stock!(@gloves, @shop, 10, actor: @owner)
    stock!(@tape, @van, 3, actor: @owner)
    sign_in_as @user
  end

  test "Undo in the toast puts it back; offline, or with a change to it still waiting on the device, it says why not" do
    visit in_org(@org, "/use?item_id=#{@gloves.id}")
    fill_in "How much? (ea)", with: "2"
    click_on "Save"
    within(".toast") do
      assert_text "Used 2 ea of Gloves."
      assert_button "Undo"
    end
    assert_empty axe_violations, "a toast with Undo"
    assert_equal 8, level(@gloves, @shop)

    go_offline
    within(".toast") do
      assert_text "Undo needs a connection."
      assert_no_button "Undo"
    end
    go_online
    within(".toast") { assert_button "Undo" }

    # A change to Gloves kept on this device and not sent yet would reach the server after the undo.
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      import("lib/offline_changes").then(({ changesOutbox }) =>
        changesOutbox("#{@user.id}", "#{@org.slug}").put({ id: "test-op", type: "usage.create", payload: { item_id: #{@gloves.id}, quantity: "1" }, label: "Gloves" })
      ).then(() => { window.dispatchEvent(new CustomEvent("offline:change-queued")); done() })
    JS
    within(".toast") do
      assert_text "A change to this is still waiting to send from this device, so it can't be undone here."
      assert_link "Waiting to send"
      assert_no_button "Undo"
    end
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      import("lib/offline_changes").then(({ changesOutbox }) => changesOutbox("#{@user.id}", "#{@org.slug}").remove("test-op"))
        .then(() => { window.dispatchEvent(new CustomEvent("offline:changes-sent")); done() })
    JS

    within(".toast") { click_on "Undo" }
    assert_selector ".toast", text: "Undone. Put back 2 ea of Gloves at Shop."
    assert_equal 10, level(@gloves, @shop)
    assert_current_path(%r{/use}, ignore_query: true)
  end

  test "a kit line short where it's coming from says so as the amount changes, and another place can be chosen" do
    stock!(@gloves, @van, 1, actor: @owner)
    kit = @org.kits.create!(name: "Van restock", lines_attributes: [ { item_id: @gloves.id, quantity: 2, position: 0 }, { item_id: @tape.id, quantity: 1, position: 1 } ])
    visit in_org(@org, "/use?kit_id=#{kit.id}")
    gloves_line, tape_line = kit.lines.order(:position)
    assert_select_value = ->(line, text) { assert_equal text, find("select[name='places[#{line.id}]'] option:checked").text }
    assert_select_value.(gloves_line, "Shop · 10 ea")
    assert_select_value.(tape_line, "Van 2 · 3 ea")
    assert_no_selector "#kit_short_#{gloves_line.id}", visible: true

    find("input[name='lines[#{tape_line.id}]']").fill_in(with: "5")
    assert_selector "#kit_short_#{tape_line.id}", text: "Only 3 ea there"
    assert_selector "[data-kit-use-target=summary]", text: "Not enough Tape where it's coming from. Choose another place or change how much."
    find("input[name='lines[#{tape_line.id}]']").fill_in(with: "3")
    assert_no_selector "[data-kit-use-target=summary]", visible: true
    assert_no_selector "#kit_short_#{tape_line.id}", visible: true

    find("select[name='places[#{gloves_line.id}]']").find("option", text: "Van 2 · 1 ea").select_option
    assert_selector "#kit_short_#{gloves_line.id}", text: "Only 1 ea there"
    find("select[name='places[#{gloves_line.id}]']").find("option", text: "Shop · 10 ea").select_option
    assert_empty axe_violations, "a kit with a place for each line"
    click_on "Use kit"
    assert_selector ".toast", text: "Used Van restock."
    assert_equal [ 8, 0 ], [ level(@gloves, @shop), level(@tape, @van) ]
    within(".toast") { click_on "Undo" }
    assert_selector ".toast", text: "Undone. Put back 2 ea of Gloves at Shop and 3 ea of Tape at Van 2."
    assert_equal [ 10, 3 ], [ level(@gloves, @shop), level(@tape, @van) ]
  end

  test "on a phone, a kit with long place names fits the screen" do
    stores = create_location(@org, name: "Heavy Diesel Stores")
    aisle = create_location(@org, name: "Aisle 01", parent: stores)
    shelf = create_location(@org, name: "Shelf A, top, behind the brake drums", parent: aisle)
    stock!(@gloves, shelf, 33, actor: @owner)
    10.times { |n| create_location(@org, name: "Bay #{n + 1}") } # enough places for the searchable picker (lib/long_selects)
    kit = @org.kits.create!(name: "PM 250 h service", lines_attributes: [ { item_id: @gloves.id, quantity: 2 } ])
    # As a phone draws it (mobile: true), where a select is as wide as its longest option.
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit in_org(@org, "/use?kit_id=#{kit.id}")
    assert_selector "select[name='places[#{kit.lines.sole.id}]'][data-controller~='searchable-select']", visible: :all
    # The card clips what sticks out, so the page doesn't scroll sideways: compare the lines with the card.
    sticks_out = page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector("form[data-controller='kit-use']").getBoundingClientRect()
        return Math.max(...[...document.querySelectorAll("[data-kit-use-target=line] *")].map(el => el.getBoundingClientRect().right)) - card.right
      })()
    JS
    assert_operator sticks_out, :<=, 0, "every line fits inside the card"
  ensure
    reset_viewport
  end
end
