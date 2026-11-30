# Devise configures Warden's session serializers when the routes are
# finalized. Rails 8 loads routes lazily in development and test, but Warden
# runs *before* the router, so the first request after boot could read a
# signed-in session with an unconfigured serializer. Load routes at boot.
#
# Active Storage applies `draw_routes` in its own after_initialize hook, which
# may run after this one, so apply it first: its public blob routes must stay
# disabled (files are served by AttachmentsController with tenant checks).
Rails.application.config.after_initialize do |app|
  ActiveStorage.draw_routes = app.config.active_storage.draw_routes != false
  app.routes_reloader.execute_unless_loaded
end
