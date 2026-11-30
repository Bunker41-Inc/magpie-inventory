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
    assert_text "Counting finished. Check the differences, then update stock."
    assert_text "To decide (1)"
    click_on "Use count"
    assert_text "Ready to update stock"
    accept_confirm { click_on "Finish and update stock", match: :first }
    assert_text "Count completed"
    assert_equal 7, level(@item, @shelf)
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
end
