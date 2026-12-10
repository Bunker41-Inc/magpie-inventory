require "application_system_test_case"

# Items with no connection (ADR-048): the device keeps the items, places and stock its person works with, and the
# items list and any item's page are drawn from them, even pages nobody opened online. Offline the way OfflineNetwork
# goes offline.
class OfflineItemsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork
  include OfflineDevice

  setup do
    @org, @user, @owner = setup_org
    @store = create_location(@org, name: "Store")
    @freezer = create_location(@org, name: "Walk-in freezer", parent: @store)
    @gloves = create_item(@org, name: "Gloves", sku: "GLV-9")
    @gloves.item_barcodes.create!(organization: @org, value: "GLOVE-1")
    @milk = create_item(@org, name: "Oat milk", min_quantity: 5)
    stock!(@gloves, @store, 10, actor: @owner)
    stock!(@milk, @freezer, 3, actor: @owner)
    sign_in_as @user
  end

  test "offline, the items list, a search and an item's page nobody opened are drawn from what the device keeps" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Gloves", "Oat milk" ])

    go_offline
    page.execute_script("location.assign('#{in_org(@org, "/items/#{@milk.id}")}')")
    assert_selector "h1", text: "Oat milk"
    assert_text "No connection: this is what's kept on this device"
    within("section", text: "On hand") { assert_text "3"; assert_text "Low stock"; assert_text "Minimum 5 ea" }
    within("section", text: "Where it is") { assert_text "Store › Walk-in freezer"; assert_text "3 ea" }
    assert_empty axe_violations, "an item's page drawn offline"

    find("[data-offline-view-target=content] header a", text: "Items").click
    assert_text "No connection: 2 items kept on this device."
    assert_link "Gloves"
    fill_in "Search items", with: "GLOVE-1"
    assert_text "No connection: 1 item kept on this device."
    assert_no_link "Oat milk"
    assert_empty axe_violations, "the items list drawn offline"

    click_on "Gloves"
    assert_selector "h1", text: "Gloves"
    within("section", text: "Details") { assert_text "GLV-9"; assert_text "GLOVE-1" }

    # Opening the app with no connection: the offline page leads to them.
    page.execute_script("location.assign('/?source=pwa')")
    assert_selector "h1", text: "You're offline"
    assert_no_text "Counts saved on this device"
    within("section", text: "Items on this device") { click_on "Items · #{@org.name}" }
    assert_link "Oat milk"
  end

  test "after someone else used this device, opening the app with no connection still shows the offline page" do
    visit in_org(@org, "/items")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    # Whoever signed in here before: what the device kept for them goes when this person's page loads (lib/pwa.js).
    page.execute_script("localStorage.setItem('magpie.offline-user', 'someone-else')")
    visit in_org(@org, "/items")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("localStorage.getItem('magpie.offline-user')") != "someone-else" }
    Timeout.timeout(5) do
      sleep 0.1 until page.evaluate_async_script(<<~JS)
        caches.match("/offline", { cacheName: "pages-v1" }).then(page => arguments[0](!!page), () => arguments[0](false))
      JS
    end
    sleep 1 # anything the worker was asked to do in the meantime has finished: the offline page must still be there

    go_offline
    page.execute_script("location.assign('/?source=pwa')")
    assert_selector "h1", text: "You're offline"
  end

  # The switch is checked as the page opens, while its screens may already be queuing work: a number typed on a count
  # straight after signing in went into this person's outbox, the switch deleted it, and nothing was sent.
  test "when someone else used this device, what it kept for them goes and this person's own queue stays" do
    visit in_org(@org, "/items")
    theirs, ours = "magpie-outbox:someone-else:#{@org.id}", "magpie-outbox:#{@user.id}:#{@org.id}"
    page.evaluate_async_script(<<~JS, theirs, ours)
      const [theirs, ours, done] = arguments
      const open = (name) => new Promise(resolve => {
        const request = indexedDB.open(name, 1)
        request.onupgradeneeded = () => request.result.createObjectStore("operations", { keyPath: "id" }).createIndex("createdAt", "createdAt")
        request.onsuccess = () => resolve(request.result)
      })
      open(theirs).then(db => { db.close(); return open(ours) }).then(db => {
        const transaction = db.transaction("operations", "readwrite")
        transaction.objectStore("operations").put({ id: "typed-just-now", status: "pending", createdAt: Date.now() })
        transaction.oncomplete = () => { db.close(); done() }
      })
    JS
    page.execute_script("localStorage.setItem('magpie.offline-user', 'someone-else')")
    visit in_org(@org, "/items")
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("localStorage.getItem('magpie.offline-user')") == @user.id.to_s }

    names = page.evaluate_async_script("indexedDB.databases().then(dbs => arguments[0](dbs.map(d => d.name)))")
    assert_not_includes names, theirs
    assert_includes names, ours
    kept = page.evaluate_async_script(<<~JS, ours)
      const [name, done] = arguments
      const request = indexedDB.open(name)
      request.onsuccess = () => {
        const get = request.result.transaction("operations").objectStore("operations").get("typed-just-now")
        get.onsuccess = () => { request.result.close(); done(!!get.result) }
      }
    JS
    assert kept, "what this person had already queued is still there to send"
  end

  test "an item renamed online shows its new name offline after the next sync" do
    visit in_org(@org, "/items")
    wait_for_device_copy(items: [ "Gloves", "Oat milk" ])
    @milk.update!(name: "Oat milk (1 L)")
    page.execute_script("dispatchEvent(new CustomEvent('offline:sync'))")
    Timeout.timeout(5) { sleep 0.1 until device_names.include?("Oat milk (1 L)") }

    go_offline
    page.execute_script("location.reload()")
    assert_link "Oat milk (1 L)"
  end
end
