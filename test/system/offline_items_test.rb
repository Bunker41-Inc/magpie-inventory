require "application_system_test_case"

# Items with no connection (ADR-048): the device keeps the items, places and stock its person works with, and the
# items list and any item's page are drawn from them, even pages nobody opened online. Offline the way OfflineNetwork
# goes offline.
class OfflineItemsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include OfflineNetwork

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
    wait_for_device_copy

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

  test "an item renamed online shows its new name offline after the next sync" do
    visit in_org(@org, "/items")
    wait_for_device_copy
    @milk.update!(name: "Oat milk (1 L)")
    page.execute_script("dispatchEvent(new CustomEvent('offline:sync'))")
    Timeout.timeout(5) { sleep 0.1 until device_names.include?("Oat milk (1 L)") }

    go_offline
    page.execute_script("location.reload()")
    assert_link "Oat milk (1 L)"
  end

  private

  def namespace = "#{@user.id}:#{@org.slug}"

  def device_names
    page.evaluate_async_script(<<~JS, "magpie-store:#{namespace}")
      const [name, done] = arguments
      const request = indexedDB.open(name)
      request.onsuccess = () => {
        const db = request.result
        if (!db.objectStoreNames.contains("items")) return done([])
        const all = db.transaction("items").objectStore("items").getAll()
        all.onsuccess = () => done(all.result.map(i => i.name))
      }
      request.onerror = () => done([])
    JS
  end

  # The device has synced, and the service worker keeps the list and an item's page.
  # Copies kept by earlier tests (other organizations) are forgotten first: the browser keeps the worker's caches.
  def wait_for_device_copy
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    page.evaluate_async_script(<<~JS)
      caches.open("pages-v1").then(async cache => {
        for (const request of await cache.keys()) if (new URL(request.url).pathname !== "/offline") await cache.delete(request)
      }).then(() => arguments[0](), () => arguments[0]())
    JS
    page.execute_script("localStorage.clear(); dispatchEvent(new CustomEvent('offline:sync'))")
    items = in_org(@org, "/items")
    Timeout.timeout(10) do
      sleep 0.1 until device_names.sort == [ "Gloves", "Oat milk" ] && page.evaluate_async_script(<<~JS, items)
        const [items, done] = arguments
        caches.open("pages-v1").then(c => c.keys()).then(keys => done([items, `${items}/:id`].every(path => keys.some(r => new URL(r.url).pathname === path))))
      JS
    end
  end
end
