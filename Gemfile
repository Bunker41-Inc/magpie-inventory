source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4", ">= 8.1.4.1"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.7"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Tailwind CSS [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"

# Authentication (see docs/DECISIONS.md ADR-006)
gem "devise", "~> 5.0"

# QR code generation for labels (pure Ruby, no native deps)
gem "rqrcode", "~> 3.2"

# PDF generation: labels, purchase orders, count reports
gem "prawn", "~> 2.5"
gem "prawn-table", "~> 0.2"

# XLSX export (write) and import (read)
gem "caxlsx", "~> 4.5"
# Export everything as one ZIP (Reports::Archive); caxlsx brings it too, but the app uses it directly.
gem "rubyzip", "~> 3.10", ">= 3.10.2", require: false
gem "roo", "~> 4.0"

# TOTP for optional multi-factor authentication
gem "rotp", "~> 6.3"

# S3-compatible object storage for Active Storage in production
gem "aws-sdk-s3", "~> 1.247", require: false

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"
# Errors recorded in our own database, with a page for staff (no outside service)
gem "solid_errors"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 2.3"
# image_processing 2 no longer brings in libvips' Ruby bindings; Active Storage's vips transformer needs them, and
# loads them itself. Not required at boot, so tools that don't touch images run without libvips installed.
gem "ruby-vips", "~> 2.2", require: false

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
  # axe-core accessibility engine (Deque); test/support/accessibility.rb runs it in system tests.
  gem "axe-core-api", "~> 4.14", require: false
  # Checks API responses in tests against docs/openapi.yaml (test/support/openapi_contract.rb).
  gem "json_schemer", "~> 2.4", require: false
end

# Stripe Billing (checkout, customer portal, signed webhooks). Inactive until
# STRIPE_SECRET_KEY / price ids are configured; see docs/DEPLOYMENT.md.
gem "stripe", "~> 22.0"
