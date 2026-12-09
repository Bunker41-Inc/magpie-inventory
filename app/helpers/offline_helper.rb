module OfflineHelper
  # The stock screens drawn offline that start by choosing an item, with the scanner head (ADR-082).
  OFFLINE_CHOOSERS = %w[move adjust waste use checkout].freeze

  # The screens this person can use offline, kept ahead of time by the service worker (offline_sync_controller.js), so
  # they open with no connection even if they weren't opened online.
  def offline_screen_paths
    paths = [ offline_changes_path, scan_path ] # the Scan page looks codes up on the device's copy (ADR-081)
    paths += [ new_transfer_path, restock_path ] if can?("stock.move")
    paths += [ new_adjustment_path, waste_path, usage_path ] if can?("stock.adjust")
    paths << new_item_path if can?("items.manage")
    paths << deliveries_path if crew_deliveries?
    paths += [ checkouts_path, new_checkout_path ] if current_organization.feature?("checkouts") && can?("checkouts.manage")
    paths
  end

  # The page's content, wrapped for drawing offline when the controller marked it (OfflineScreen, ADR-049).
  def offline_screen_tag(&)
    content = capture(&)
    return content unless offline_screen
    data = { controller: "offline-view", offline_view_kind_value: offline_screen[:kind], offline_view_user_value: current_user.id,
             offline_view_org_value: current_organization.slug, offline_view_items_url_value: items_path,
             offline_view_mutations_url_value: offline_mutations_path, offline_view_changes_url_value: offline_changes_path,
             offline_view_config_value: offline_screen[:config].to_json,
             action: "turbo:render@document->offline-view#pageRendered scanner:scanned@window->offline-view#scanned" }
    tag.div(data:) { tag.div(content, data: { offline_view_target: "content" }) + render("shared/offline_icons") + offline_scanner }
  end

  # The scanner head the chooser drawn offline uses, in "choose" mode (the item is found on the device).
  def offline_scanner
    return "".html_safe unless OFFLINE_CHOOSERS.include?(offline_screen[:kind])
    tag.template(render("shared/pick_scanner", mode: "choose"), data: { offline_view_target: "scanner" })
  end
end
