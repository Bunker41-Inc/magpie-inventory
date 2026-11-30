# URLs that work outside a request (Turbo broadcasts, mailers, jobs) must name
# their organization explicitly because there is no SCRIPT_NAME to inherit.
module TenantUrlHelper
  def tenant_options(organization) = { script_name: TenantPath.prefix(organization) }
end
