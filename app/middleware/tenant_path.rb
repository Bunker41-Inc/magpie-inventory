# Moves the "/o/<slug>" tenant prefix from PATH_INFO into SCRIPT_NAME.
#
#   /o/acme/items/5  →  SCRIPT_NAME="/o/acme", PATH_INFO="/items/5"
#
# Routes are then written without a tenant segment, and every URL helper
# called during the request automatically includes the prefix (Rails builds
# URLs from request.script_name). The slug is only a hint: TenantContext
# still verifies an active membership on every request.
class TenantPath
  PATTERN = %r{\A/o/([a-z0-9]+(?:-[a-z0-9]+)*)(/.*)?\z}
  ENV_KEY = "magpie.organization_slug"

  def initialize(app)
    @app = app
  end

  def call(env)
    if (match = env["PATH_INFO"].to_s.match(PATTERN))
      env[ENV_KEY] = match[1]
      env["SCRIPT_NAME"] = "#{env['SCRIPT_NAME']}/o/#{match[1]}"
      env["PATH_INFO"] = match[2].presence || "/"
    end
    @app.call(env)
  end

  def self.prefix(organization) = "/o/#{organization.slug}"

  # Routing constraint for tenant-only routes.
  module Required
    def self.matches?(request) = request.env[ENV_KEY].present?
  end

  module Absent
    def self.matches?(request) = request.env[ENV_KEY].blank?
  end
end
