require "application_system_test_case"

class CountingSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    @item.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    stock!(@item, @shelf, 10, actor: @owner)
    sign_in_as @user
  end

  test "count by typing and by a hardware scanner, then review and complete" do
    visit in_org(@org, "/counts/new")
    find("label", text: "A location").click
    check "Shelf"
    click_on "Start counting"
    assert_text "Counting started"

    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "6"
    input.send_keys(:enter)
    count = @org.stock_counts.last
    assert_selector "##{ActionView::RecordIdentifier.dom_id(count.lines.sole)} [data-role='state'] .text-success", wait: 5
    assert_equal 6, count.lines.sole.reload.counted_quantity

    # A USB scanner types fast and presses Enter while nothing is focused.
    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of "GLOVE-1") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
    assert_text "Gloves · Shelf: 7", wait: 5
    assert_equal 7, count.lines.sole.reload.counted_quantity
    assert_selector "[data-count-session-target='sync']", text: "Saved"

    # Every line is counted, so no "not counted yet" (it used the numbers from page load), and no "reviewer":
    # an owner finishes the count themselves.
    message = accept_confirm(wait: 10) { click_on "Done counting" } # sends anything waiting first, then asks
    assert_equal "Finish counting? Next you'll check any differences before stock changes.", message
    assert_text "Counting finished"
    assert_text "You counted 1 item"
    click_on "Check the differences"
    assert_text "To decide (1)"
    click_on "Use count"
    assert_text "Ready to update stock"
    accept_confirm { click_on "Finish and update stock", match: :first }
    assert_text "Count completed"
    assert_equal 7, level(@item, @shelf)
  end

  test "a number far off what was expected is asked about, and saved all the same; a blind count never asks" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "40"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='last'].text-warning", text: "That's a lot more than the 10 ea expected — right?"
    Timeout.timeout(5) { sleep 0.05 until count.lines.sole.reload.counted_quantity == 40 }
    input.fill_in with: "11"
    input.send_keys(:enter)
    Timeout.timeout(5) { sleep 0.05 until count.lines.sole.reload.counted_quantity == 11 }
    assert_no_text "expected — right?"

    blind = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything", blind: true).tap(&:save).count
    member = create_user
    add_member(@org, member, "member")
    sign_in_as member
    visit in_org(@org, "/counts/#{blind.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "40"
    input.send_keys(:enter)
    Timeout.timeout(5) { sleep 0.05 until blind.lines.sole.reload.counted_quantity == 40 }
    assert_no_text "expected"
    assert_no_selector ".text-warning", text: "right?"
  end

  test "a number typed before the count's lines have arrived is still asked about once they do" do
    # The page loads the count's lines (with what's expected) just after it opens; on a busy device a number can be typed
    # first. Holding that load back for a moment makes it happen every time.
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      const fetchNow = window.fetch.bind(window)
      window.fetch = (input, init) => String(input?.url || input).includes("/snapshot")
        ? new Promise(resolve => setTimeout(resolve, 1500)).then(() => fetchNow(input, init))
        : fetchNow(input, init)
    JS
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "40"
    input.send_keys(:enter)
    assert_selector "[data-count-session-target='last'].text-warning", text: "That's a lot more than the 10 ea expected — right?"
    Timeout.timeout(5) { sleep 0.05 until count.lines.sole.reload.counted_quantity == 40 }
  ensure
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script) if script
  end

  test "an entry refused because counting finished is listed with its reason until it's cleared" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    # Someone taps Done counting while this device is offline, so it never hears and the page stays as it was.
    count.update_columns(status: "in_review")

    input = find("input[aria-label^='Counted quantity of Gloves']")
    input.fill_in with: "4"
    input.send_keys(:enter)
    within("[data-count-session-target='sync']") do
      assert_text "1 couldn't be saved", wait: 5
      click_on "See why"
    end
    within("#count-refused") do
      assert_text "Gloves: 4"
      assert_text "Counting has finished on this count"
    end
    assert_nil count.lines.sole.reload.counted_quantity

    # Opening the count again shows its review, and the refused entry is still listed there until it's cleared.
    visit current_url
    assert_text "In review"
    within("#count-refused") do
      assert_text "Gloves: 4"
      click_on "Clear these"
    end
    assert_no_selector "#count-refused", visible: true

    # Cleared from the device, not just the screen.
    stored = page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      const open = indexedDB.open("magpie-outbox:#{@user.id}:#{@org.slug}")
      open.onsuccess = () => { const all = open.result.transaction("operations").objectStore("operations").count(); all.onsuccess = () => done(all.result) }
      open.onerror = () => done(-1)
    JS
    assert_equal 0, stored
  end

  test "first stocktake before the catalog exists: scan unknown codes, name them, complete" do
    empty_org, owner_user, = setup_org
    shop = create_location(empty_org, name: "Shop")
    sign_in_as owner_user

    visit in_org(empty_org, "/counts/new")
    click_on "Start counting"
    assert_text "Start scanning"

    page.execute_script("document.activeElement.blur()")
    2.times do
      page.execute_script(<<~JS)
        for (const ch of "NEW-100") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
        document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
      JS
      assert_selector "[data-count-session-target='sync']", text: "Saved", wait: 5
    end
    count = empty_org.stock_counts.last
    Timeout.timeout(5) { sleep 0.05 until count.unknown_scans.count == 2 }
    within("#found-codes") do
      assert_text "NEW-100"
      assert_text "2 counted", wait: 5
      find("input[aria-label='Name for NEW-100']").fill_in(with: "Door hinges")
      click_on "Add item"
    end
    assert_text "Added Door hinges and counted 2"
    assert_no_selector "#found-codes section"
    item = empty_org.items.find_by!(name: "Door hinges")
    assert_selector "##{ActionView::RecordIdentifier.dom_id(count.lines.sole)}", text: "Door hinges"

    accept_confirm(wait: 10) { click_on "Done counting" } # sends anything waiting first, then asks
    assert_text "Counting finished"
    click_on "Check the differences"
    accept_confirm { click_on "Finish and update stock", match: :first }
    assert_text "Count completed"
    assert_equal 2, level(item, shop)
  end

  test "count in packs: type cases and loose units, and scan a case's barcode (ADR-026)" do
    pack = @item.item_packs.create!(organization: @org, name: "Case", quantity: 12)
    @item.item_barcodes.create!(organization: @org, value: "GLOVE-CASE", item_pack: pack)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    line = count.lines.sole
    visit in_org(@org, "/counts/#{count.id}")

    find("summary", text: "Count in packs").click
    find("input[aria-label='Case (12 ea), Gloves at Shelf']").fill_in with: "3"
    find("input[aria-label='Loose (ea), Gloves at Shelf']").fill_in with: "2"
    assert_text "= 38 ea"
    click_on "Set count"
    assert_selector "##{ActionView::RecordIdentifier.dom_id(line)} [data-role='state'] .text-success", wait: 5
    assert_equal 38, line.reload.counted_quantity
    assert_equal "38", find("input[aria-label^='Counted quantity of Gloves']").value

    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      for (const ch of "GLOVE-CASE") document.body.dispatchEvent(new KeyboardEvent("keydown", { key: ch, bubbles: true }));
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    JS
    assert_text "Gloves · Shelf: 50 ea (+1 case)", wait: 5
    assert_equal 50, line.reload.counted_quantity
  end

  test "a purchase order line takes the item's ordering pack (ADR-026)" do
    @org.update!(features: %w[purchasing])
    @org.vendors.create!(name: "Safety Supply")
    @item.item_packs.create!(organization: @org, name: "Case", quantity: 12, for_ordering: true)
    visit in_org(@org, "/purchase_orders/new")
    click_on "Add line"
    picker = all("input[role=combobox][aria-label='Item']").last
    picker.fill_in with: "Glo"
    find("[role=option]", text: "Gloves").click
    assert_equal "Gloves", picker.value
    assert_equal @item.id.to_s, all("input[type=hidden][name$='[item_id]']", visible: false).last.value
    assert_equal "12", all("input[name$='[units_per_package]']").last.value
  end

  test "one item at a time: tap +1, type a number, skip, come back, and finish" do
    tape = create_item(@org, name: "Tape")
    box = tape.item_packs.create!(organization: @org, name: "Box", quantity: 12)
    stock!(tape, @shelf, 30, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    click_on "One at a time"
    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_no_selector "input[aria-label^='Counted quantity of Gloves']" # the list is put away

    # Shelf order, then by name: Gloves first. Three taps, sent one by one.
    assert_selector "h2", text: "Gloves"
    assert_text "Item 1 of 2 · 2 to go"
    assert_text "Not counted yet"
    3.times { click_on "+1" }
    assert_selector "[data-role='wheels'][data-value='3']"
    gloves = count.lines.find_by!(item: @item)
    Timeout.timeout(5) { sleep 0.05 until gloves.reload.counted_quantity == 3 }
    assert_text "Item 1 of 2 · 1 to go"
    click_on "Next item"

    # Tape comes in boxes of 12: one box and two loose.
    assert_selector "h2", text: "Tape"
    click_on "Box (12 ea)"
    click_on "+1 Box"
    assert_selector "[data-role='wheels'][data-value='12']"
    click_on "Each (ea)"
    2.times { click_on "+1" }
    assert_selector "[data-role='wheels'][data-value='14']"
    assert_text "1 × Box + 2 loose"
    # The thumbwheel: ten at a time, and never below zero.
    click_on "+10"
    assert_selector "[data-role='wheels'][data-value='24']"
    click_on "−10"
    assert_selector "[data-role='wheels'][data-value='14']"
    tape_line = count.lines.find_by!(item: tape)
    Timeout.timeout(5) { sleep 0.05 until tape_line.reload.counted_quantity == 14 && tape_line.entries.count == 5 }
    assert_equal({ box.id.to_s => "1" }, tape_line.entries.order(:id).first.packs)
    # Dragging the thumbwheel: one for each rib (16 px) that passes, sent as one entry when it's let go. In the iPhone
    # app it turns off iOS's swipe back from anywhere, which took the drag (ADR-094).
    wheel = find("[data-role='ribs'][data-controller~='bridge--swipe-back']")
    page.driver.browser.action.move_to(wheel.native).click_and_hold.move_by(48, 0).release.perform
    assert_selector "[data-role='wheels'][data-value='17']"
    page.driver.browser.action.move_to(wheel.native).click_and_hold.move_by(-32, 0).release.perform
    assert_selector "[data-role='wheels'][data-value='15']"
    Timeout.timeout(5) { sleep 0.05 until tape_line.reload.counted_quantity == 15 && tape_line.entries.count == 7 }

    # The click is off until it's turned on, then remembered on this device. Its switch sits by One at a time.
    assert_selector "button[aria-label='Click sound'][aria-pressed='false']"
    find("button[aria-label='Click sound']").click
    assert_selector "button[aria-label='Click sound'][aria-pressed='true']"
    assert_equal "on", page.evaluate_script("localStorage.getItem('magpie:count-sound')")

    # Back to Gloves to fix it by typing.
    click_on "Back"
    assert_selector "h2", text: "Gloves"
    assert_selector "[data-role='wheels'][data-value='3']"
    # Tapping the number opens typing (Escape puts it away); the keyboard key does the same.
    find("[data-role='wheels']").click
    assert_selector "input#tally-typed:focus"
    find("input#tally-typed").send_keys(:escape)
    assert_no_selector "input#tally-typed"
    find("button[aria-label='Type a number']").click
    assert_selector "button[aria-label='Type a number'][aria-expanded='true']"
    fill_in "How many in all (ea)?", with: "90"
    click_on "Set"
    assert_selector "[data-role='message'].text-warning", text: "That's a lot more than the 10 ea expected — right?"
    Timeout.timeout(5) { sleep 0.05 until gloves.reload.counted_quantity == 90 }
    find("button[aria-label='Type a number']").click
    fill_in "How many in all (ea)?", with: "9"
    click_on "Set"
    Timeout.timeout(5) { sleep 0.05 until gloves.reload.counted_quantity == 9 }
    click_on "Next item"
    assert_text "Everything here is counted"

    # Done counting from the end of the list: the finish screen.
    accept_confirm(wait: 10) { click_on "Done counting", match: :first }
    assert_selector "h1", text: "Counting finished"
    assert_text "You counted 2 items"
    assert count.reload.in_review?
  ensure
    page.execute_script("localStorage.removeItem('magpie:count-mode'); localStorage.removeItem('magpie:count-sound')") rescue nil
  end

  test "one item at a time: every press of the clicker shows, even a quick tap, and −1 waits at zero" do
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "[data-count-session-target='sync']", text: "Saved"
    click_on "One at a time"
    assert_selector "h2", text: "Gloves"
    # Each press, with how long it showed (lib/press.js holds .is-pressed long enough to see on a quick tap).
    page.execute_script(<<~JS)
      window.presses = []
      const started = new Map()
      new MutationObserver(records => records.forEach(({ target }) => {
        if (target.classList.contains("is-pressed")) { if (!started.has(target)) started.set(target, performance.now()) }
        else if (started.has(target)) { window.presses.push([target.dataset.role, performance.now() - started.get(target)]); started.delete(target) }
      })).observe(document.body, { subtree: true, attributes: true, attributeFilter: ["class"] })
    JS
    presses = ->(role) { page.evaluate_script("window.presses").select { |pressed, _| pressed == role }.map(&:last) }

    # Nothing to take off yet: −1 and −10 are faded and stay up when tapped.
    assert_selector "button[aria-label='One less'][aria-disabled='true']"
    assert_selector "button[data-role='minus-ten'][aria-disabled='true']"
    find("button[aria-label='One less']").click
    assert_text "Not counted yet"

    # Held down, the plunger stays down; let go, it comes back up and counts.
    plunger = find("button.plunger")
    page.driver.browser.action.move_to(plunger.native).click_and_hold.perform
    assert_selector "button.plunger.is-pressed"
    page.driver.browser.action.release.perform
    assert_no_selector "button.plunger.is-pressed"
    assert_selector "[data-role='wheels'][data-value='1']"
    assert_no_selector "button[aria-label='One less'][aria-disabled]"

    # A quick tap still shows as a press.
    plunger.click
    assert_selector "[data-role='wheels'][data-value='2']"
    Timeout.timeout(5) { sleep 0.05 until presses.("plus").size == 2 }
    assert_operator presses.("plus").last, :>=, 100

    # So does a key: Space on −1.
    find("button[aria-label='One less']").send_keys(:space)
    assert_selector "[data-role='wheels'][data-value='1']"
    Timeout.timeout(5) { sleep 0.05 until presses.("minus").size == 1 }

    # Back at zero, −1 is faded again.
    find("button[aria-label='One less']").click
    assert_selector "[data-role='wheels'][data-value='0']"
    assert_selector "button[aria-label='One less'][aria-disabled='true']"
    assert_selector "button[data-role='minus-ten'][aria-disabled='true']"
    Timeout.timeout(5) { sleep 0.05 until presses.("minus").size == 2 }
    gloves = count.lines.find_by!(item: @item)
    Timeout.timeout(5) { sleep 0.05 until gloves.reload.entries.count == 4 }
    assert_equal 0, gloves.counted_quantity
  ensure
    page.execute_script("localStorage.removeItem('magpie:count-mode')") rescue nil
  end

  test "one item at a time: skipping leaves an item to count, and None here counts it as zero" do
    tape = create_item(@org, name: "Tape")
    stock!(tape, @shelf, 3, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    visit in_org(@org, "/counts/#{count.id}")
    click_on "One at a time"
    assert_selector "h2", text: "Gloves"
    click_on "Skip for now"
    assert_selector "h2", text: "Tape"
    click_on "None here"
    assert_text "That's the end of the list"
    assert_text "You skipped 1 item."
    tape_line = count.lines.find_by!(item: tape)
    Timeout.timeout(5) { sleep 0.05 until tape_line.reload.counted? }
    assert_equal 0, tape_line.counted_quantity
    click_on "Count the skipped item"
    assert_selector "h2", text: "Gloves"

    click_on "List" # the list again, as it was
    assert_selector "input[aria-label^='Counted quantity of Gloves']"

    # A computer always opens on the list, even after counting one at a time; touch screens start one at a time and
    # remember (one_at_a_time_test).
    click_on "One at a time"
    assert_selector "h2", text: "Gloves"
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "button[aria-pressed='true']", text: "List"
    assert_selector "input[aria-label^='Counted quantity of Gloves']"
    assert_nil page.evaluate_script("localStorage.getItem('magpie:count-mode')")
  ensure
    page.execute_script("localStorage.removeItem('magpie:count-mode')") rescue nil
  end

  test "one item at a time on a phone stays one at a time when the place changes or the page refreshes" do
    back = create_location(@org, name: "Back room")
    tape = create_item(@org, name: "Tape")
    stock!(tape, back, 3, actor: @owner)
    count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    viewport(390, 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit in_org(@org, "/counts/#{count.id}")
    assert_selector "button[aria-pressed='true']", text: "One at a time" # a touch screen starts here

    # Another place is the same page with ?location_id=, which Turbo morphs in as a refresh of the server's copy.
    select "Back room", from: "Counting at"
    assert_current_path(/location_id=#{back.id}/)
    assert_selector "h2", text: "Tape"
    assert_text "Item 1 of 1"
    assert_selector "button[aria-pressed='true']", text: "One at a time"
    assert_no_selector "input[aria-label^='Counted quantity of']" # the list stays put away
    2.times { find("button", exact_text: "+1").click }
    assert_selector "[data-role='wheels'][data-value='2']"

    # The count changed for everyone (Counts::Broadcaster.count_updated): the same morph, the counter as it was.
    page.execute_script("document.body.dataset.beforeRefresh = ''; Turbo.session.refresh(document.baseURI)")
    assert_no_selector "body[data-before-refresh]" # morphed away
    assert_selector "#count-tally [data-role='sync']", text: "Saved"
    assert_selector "h2", text: "Tape"
    assert_selector "[data-role='wheels'][data-value='2']"
    assert_no_selector "input[aria-label^='Counted quantity of']"

    # Done at one place, the next starts at its first item.
    click_on "Next item"
    assert_text "Everything here is counted"
    select "Shelf", from: "Counting at"
    assert_selector "h2", text: "Gloves"
    assert_selector "button[aria-pressed='true']", text: "One at a time"
  ensure
    page.execute_script("localStorage.removeItem('magpie:count-mode')") rescue nil
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) rescue nil
    reset_viewport
  end
end
