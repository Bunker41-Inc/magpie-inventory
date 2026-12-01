require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Encrypted attributes (MFA secrets, webhook signing secrets). Set these via
  # the production credentials (active_record_encryption.*) or the environment, which wins.
  # `.presence` matters: Kamal passes unset secrets as empty strings.
  encryption = Rails.application.credentials.active_record_encryption || {}
  config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"].presence || encryption[:primary_key]
  config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"].presence || encryption[:deterministic_key]
  config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"].presence || encryption[:key_derivation_salt]

  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  # S3-compatible object storage (AWS S3, Cloudflare R2, MinIO, Backblaze B2…).
  config.active_storage.service = ENV.fetch("ACTIVE_STORAGE_SERVICE", "amazon").to_sym

  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  config.assume_ssl = ENV.fetch("ASSUME_SSL", "true") == "true"

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies. FORCE_SSL=false is only
  # for trying a copy over plain HTTP on your own computer or network (docs/SELF_HOSTING.md).
  config.force_ssl = ENV.fetch("FORCE_SSL", "true") == "true"
  config.ssl_options = { hsts: { expires: 1.year, subdomains: true }, redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Set host to be used by links generated in mailer templates.
  protocol = config.force_ssl ? "https" : "http"
  config.action_mailer.default_url_options = { host: ENV.fetch("APP_HOST", "magpieinventory.com"), protocol: }
  # Absolute URLs for images in emails (the logo).
  config.action_mailer.asset_host = "#{protocol}://#{ENV.fetch("APP_HOST", "magpieinventory.com")}"
  config.action_mailer.delivery_method = :smtp
  # The demo site (ADR-035) sends no email: its logins are shared and public.
  config.action_mailer.perform_deliveries = ENV["DEMO_SITE"] != "1"
  smtp_settings = { address: ENV.fetch("SMTP_ADDRESS", "localhost"), port: ENV.fetch("SMTP_PORT", 587).to_i, enable_starttls_auto: true }
  # Authenticate only when a login is configured (IP-allowlisted relays need none): smtp.user_name and
  # smtp.password in the credentials, or SMTP_USERNAME and SMTP_PASSWORD, which win.
  smtp = Rails.application.credentials.smtp || {}
  smtp_user = ENV["SMTP_USERNAME"].presence || smtp[:user_name]
  if smtp_user.present?
    smtp_settings.merge!(user_name: smtp_user, password: ENV["SMTP_PASSWORD"].presence || smtp[:password], authentication: :plain)
  end
  config.action_mailer.smtp_settings = smtp_settings

  # Specify outgoing SMTP server. Remember to add smtp/* credentials via bin/rails credentials:edit.
  # config.action_mailer.smtp_settings = {
  #   user_name: Rails.application.credentials.dig(:smtp, :user_name),
  #   password: Rails.application.credentials.dig(:smtp, :password),
  #   address: "smtp.example.com",
  #   port: 587,
  #   authentication: :plain
  # }

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Enable DNS rebinding protection and other `Host` header attacks.
  # Only accept requests for configured hostnames (DNS rebinding protection).
  allowed_hosts = ENV.fetch("APP_HOSTS", ENV.fetch("APP_HOST", "")).split(",").map(&:strip).compact_blank
  config.hosts.concat(allowed_hosts) if allowed_hosts.any?
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
  # config.hosts = [
  #   "example.com",     # Allow requests from example.com
  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }

  # Magpie staff need two-factor sign-in to open a customer organization (Support, ADR-029).
  config.x.support_requires_two_factor = true
end
