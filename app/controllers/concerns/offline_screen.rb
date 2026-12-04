# A screen that works with no connection (ADR-049): the service worker keeps it, and offline the layout's
# offline_view_controller.js draws it from what the device keeps (Offline::Catalog), with `config` for what the device
# doesn't have (which places this person may use, the reasons to choose from, open jobs).
module OfflineScreen
  extend ActiveSupport::Concern

  included { helper_method :offline_screen }

  private

  # shell: one copy kept for every page of its kind (an item's edit page, /items/:id/edit), not one per address.
  def offline_screen!(kind, shell: false, **config)
    @offline_screen = { kind:, config: }
    response.headers[shell ? "X-Offline-Shell" : "X-Offline-Cacheable"] = "1"
  end

  def offline_screen = @offline_screen

  def reason_options(reasons) = reasons.map { |key| [ key, StockMovement::REASON_LABELS.fetch(key, key.humanize) ] }
end
