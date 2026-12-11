require "application_system_test_case"

class MobileLayoutTest < ApplicationSystemTestCase
  setup do
    viewport(390, 844)
    @org, @user, @owner = setup_org
    loc = create_location(@org, name: "Store")
    item = create_item(@org, name: "A very long item name that should wrap nicely on small phone screens without overflow")
    stock!(item, loc, 4, actor: @owner)
    # A waiting approval request, so the approvals screens and the item's
    # "Waiting for approval" section are part of the layout check.
    @org.update!(require_adjustment_approval: true)
    adjustment = Inventory::Adjustment.new(change: "remove", quantity: "1", reason: "damage", note: "A long note explaining exactly what happened to it")
    adjustment.organization, adjustment.actor, adjustment.item, adjustment.location = @org, add_member(@org, nil, "member"), item, loc
    adjustment.idempotency_key = SecureRandom.uuid
    assert adjustment.save, adjustment.errors.full_messages.to_sentence
    @request = adjustment.request
    @item = item
    sign_in_as @user
  end

  teardown { reset_viewport }

  test "phone layout: tab bar, no horizontal overflow, more menu" do
    visit in_org(@org, "/")
    assert_operator page.evaluate_script("window.innerWidth"), :<, 640, "running at phone width"
    [ "/", "/items", "/locations", "/counts", "/activity", "/settings", "/adjustment_requests",
      "/adjustment_requests/#{@request.id}", "/items/#{@item.id}" ].each do |path|
      visit in_org(@org, path)
      overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      assert_operator overflow, :<=, 0, "horizontal overflow on #{path}"
    end
    visit in_org(@org, "/")
    assert_selector "nav[aria-label='Primary'] button[aria-label='Scan a barcode']"
    find("a.tab-item", text: "More").click
    assert_selector "dialog#more-menu[open]"
    assert_text "Your account"
  end

  # WCAG 1.4.10 at 320 px, with the text made wider than any font makes it: CI's Linux fonts are wider than a Mac's, and
  # the item page's buttons once stuck out beside the photo there. Letter spacing widens text the same way everywhere.
  test "the item page fits 320 px with wide text: its buttons get their own row under the photo" do
    viewport(320, 800)
    tool = create_item(@org, name: "Impact driver", item_type: "equipment")
    stock!(tool, @org.locations.first, 1, actor: @owner)
    visit in_org(@org, "/items/#{tool.id}")
    assert_link "Update stock"
    page.execute_script(%(const s = document.createElement("style"); s.textContent = "* { letter-spacing: 0.08em }"; document.head.append(s)))
    overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    assert_operator overflow, :<=, 0, "the item page scrolls sideways at 320 px"
  end

  # iOS zooms into a field with text under 16px when it's focused, and stays
  # zoomed with the layout off screen. On touch screens fields are 16px; the
  # viewport isn't locked, so pinch-to-zoom still works.
  test "on touch screens fields are big enough that focusing one doesn't zoom the page" do
    font_size = ->(selector) { evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).fontSize") }
    visit in_org(@org, "/items")
    assert_equal "15px", font_size.("input[name=q]"), "with a mouse"

    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit in_org(@org, "/items")
    assert evaluate_script("matchMedia('(pointer: coarse)').matches"), "touch screen emulated"
    assert_equal "16px", font_size.("input[name=q]")
    assert_no_match(/maximum-scale|user-scalable/, find("meta[name=viewport]", visible: false)[:content])
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end
end
