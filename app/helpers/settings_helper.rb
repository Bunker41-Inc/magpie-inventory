module SettingsHelper
  def settings_navigation
    nav = []
    # The third value is what counts as being on that page: a path prefix, or several.
    nav << [ "General", settings_organization_path, [ settings_organization_path, /\A#{Regexp.escape(settings_root_path)}\/?\z/ ] ] if can?("settings.manage")
    nav << [ "People", settings_members_path, [ "/o/#{current_organization.slug}/settings/members", "/o/#{current_organization.slug}/settings/invitations" ] ] if can?("members.manage")
    nav << [ "Roles", settings_roles_path, settings_roles_path ] if can?("members.manage")
    if can?("settings.manage")
      nav << [ "Custom fields", settings_custom_fields_path, settings_custom_fields_path ]
      nav << [ "Units of measure", settings_units_path, settings_units_path ]
      nav << [ "Categories", settings_categories_path, settings_categories_path ]
      nav << [ "Tags", settings_tags_path, settings_tags_path ]
    end
    nav << [ "Vendors", settings_vendors_path, settings_vendors_path ]
    nav << [ "API & webhooks", settings_developers_path, settings_developers_path ] if can?("api.manage")
    nav << [ "Plan & billing", settings_billing_path, settings_billing_path ] if can?("billing.manage")
    nav << [ "Import", imports_path, "/o/#{current_organization.slug}/imports" ] if can?("data.import")
    nav << [ "Support access", settings_support_access_path, settings_support_access_path ] if current_membership.owner?
    nav
  end

  # Where the Settings link goes: the first section this person can use, or
  # nil when that's only the vendor list everyone can read.
  def settings_entry_path
    nav = settings_navigation
    return if nav.all? { |name, _| name == "Vendors" } && !can?("purchasing.manage")
    can?("settings.manage") ? settings_root_path : nav.first[1]
  end

  def settings_current?(match)
    Array(match).any? { |m| m.is_a?(Regexp) ? request.path.match?(m) : request.path.start_with?(m) }
  end

  def settings_section(title, description = nil, &block)
    render "settings/section", title:, description:, body: capture(&block)
  end
end
