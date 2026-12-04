# What a device keeps for offline use, in a system test (ADR-048, ADR-049).
module OfflineDevice
  def device_namespace = "#{@user.id}:#{@org.slug}"

  def device_names
    page.evaluate_async_script(<<~JS, "magpie-store:#{device_namespace}")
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

  # Syncs the device and waits until the service worker keeps the items list, an item's page and the given screens.
  # Copies kept by earlier tests (other organizations) are forgotten first: the browser keeps the worker's caches.
  def wait_for_device_copy(items:, screens: [])
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script("!!navigator.serviceWorker?.controller") }
    page.evaluate_async_script(<<~JS)
      caches.open("pages-v1").then(async cache => {
        for (const request of await cache.keys()) if (new URL(request.url).pathname !== "/offline") await cache.delete(request)
      }).then(() => arguments[0](), () => arguments[0]())
    JS
    page.execute_script("localStorage.clear(); dispatchEvent(new CustomEvent('offline:sync'))")
    list = in_org(@org, "/items")
    paths = [ list, "#{list}/:id", *screens.map { |s| in_org(@org, s) } ]
    # The worker keeps a dozen screens one after another: a slow machine (CI) takes a while.
    Timeout.timeout(30) do
      sleep 0.1 until device_names.sort == items.sort && page.evaluate_async_script(<<~JS, paths)
        const [paths, done] = arguments
        caches.open("pages-v1").then(c => c.keys()).then(keys => done(paths.every(path => keys.some(r => new URL(r.url).pathname === path))))
      JS
    end
  end
end
