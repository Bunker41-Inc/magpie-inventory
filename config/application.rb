require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module MagpieInventory
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Ledger immutability is enforced with triggers, which schema.rb cannot represent.
    config.active_record.schema_format = :sql

    # Times are stored in UTC; each request switches to the organization's zone.
    config.time_zone = "UTC"
    # Lets a message be a whole sentence of its own ("The passwords don't match…", config/locales/en.yml).
    config.active_model.i18n_customize_full_message = true

    config.generators do |g|
      g.helper false
      g.jbuilder false
      g.system_tests nil
    end

    # Active Storage: files are private and served through authorization checks
    # (AttachmentsController), never through public permanent URLs.
    # Active Storage's own blob routes are public to anyone holding a signed id,
    # so they're disabled. Files are served by AttachmentsController, which
    # checks the organization and membership on every request.
    config.active_storage.draw_routes = false
    config.active_storage.urls_expire_in = 5.minutes
    config.active_storage.variant_processor = :vips

    config.action_cable.mount_path = nil # mounted in config/routes.rb

    # Nothing is emailed to the shared demo account (ADR-046).
    config.action_mailer.interceptors = %w[Demo::MailInterceptor]

    require_relative "../app/middleware/tenant_path"
    config.middleware.insert_before Rack::Runtime, TenantPath

    config.action_dispatch.rescue_responses["Authorization::NotAuthorized"] = :forbidden
    config.action_dispatch.rescue_responses["Inventory::Ledger::Error"] = :unprocessable_content
  end
end
