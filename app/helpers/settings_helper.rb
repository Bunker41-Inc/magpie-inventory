module SettingsHelper
  # Settings in groups (ADR-062, ADR-069): [[group, [[label, path, match], …]], …], leaving out what this person can't use.
  # The match is what counts as being on that page: a path prefix, or several.
  def settings_navigation_groups
    org = "/o/#{current_organization.slug}"
    [
      [ "Organization", [
        ([ "General", settings_organization_path, [ settings_organization_path, /\A#{Regexp.escape(settings_root_path)}\/?\z/ ] ] if can?("settings.manage")),
        ([ "Plan & billing", settings_billing_path, settings_billing_path ] if can?("billing.manage")),
        ([ "Support access", settings_support_access_path, settings_support_access_path ] if current_membership.owner?)
      ] ],
      [ "Team", [
        ([ "People", settings_members_path, [ "#{org}/settings/members", "#{org}/settings/invitations" ] ] if can?("members.manage")),
        ([ "Roles", settings_roles_path, settings_roles_path ] if can?("members.manage"))
      ] ],
      [ "Items", [
        ([ "Custom fields", settings_custom_fields_path, settings_custom_fields_path ] if can?("settings.manage")),
        ([ "Units of measure", settings_units_path, settings_units_path ] if can?("settings.manage")),
        ([ "Tags", settings_tags_path, settings_tags_path ] if can?("settings.manage")),
        [ "Vendors", settings_vendors_path, settings_vendors_path ]
      ] ],
      [ "Data", [
        ([ "Import", imports_path, [ "#{org}/imports" ] ] if can?("data.import")),
        ([ "API & webhooks", settings_developers_path, settings_developers_path ] if can?("api.manage"))
      ] ],
      # Reports until ADR-069, with the same permissions.
      [ "Security & audit", (can?("reports.view") && can?("audit.view") ? [
        [ "Audit log", settings_audit_log_path, settings_audit_log_path ],
        [ "User activity", settings_user_activity_path, settings_user_activity_path ]
      ] : []) ]
    ].map { |group, entries| [ group, entries.compact ] }.reject { |_, entries| entries.empty? }
  end

  def settings_navigation = settings_navigation_groups.flat_map(&:last)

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

  # An hour of the day as people say it: "Midnight", "7 am", "Noon", "9 pm".
  def hour_of_day(hour) = { 0 => "Midnight", 12 => "Noon" }.fetch(hour) { "#{hour % 12} #{hour < 12 ? 'am' : 'pm'}" }

  # When the organization holds alerts overnight (ADR-079), else nil.
  def alert_quiet_hours(organization)
    from, til = organization.alert_quiet_from, organization.alert_quiet_until
    "between #{hour_of_day(from)} and #{hour_of_day(til)}" if organization.alert_quiet_hours && from != til
  end
end
