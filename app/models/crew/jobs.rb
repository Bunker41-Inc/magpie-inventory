module Crew
  # The everyday jobs a crew Home can offer as big buttons (ADR-034). A role
  # picks its own (Settings › Roles); otherwise the business type's set
  # (Organizations::Presets). A job someone can't do here (a module that's
  # off, a permission they don't have) isn't shown.
  module Jobs
    KEYS = %w[count waste use pick deliveries move restock checkout checkin find].freeze

    # How each is described in Settings › Roles. Home uses the business's own
    # words for writing off and using stock.
    SETTINGS_LABELS = {
      "count" => "Count stock (the counts they're on)", "waste" => "Write off stock (waste, damaged or lost)", "use" => "Use stock (on a job or for a service)",
      "pick" => "Pick an order", "deliveries" => "Delivery arrived", "move" => "Move stock", "restock" => "Restock my van",
      "checkout" => "Check out a tool", "checkin" => "Return a tool", "find" => "Find an item"
    }.freeze

    module_function

    # The role's jobs in its order, or the business type's.
    def keys_for(role, organization)
      list = role.crew_jobs.presence || organization.preset.crew_jobs
      list & KEYS
    end

    def available?(key, membership)
      org = membership.organization
      case key
      when "count" then membership.can?("counts.perform")
      when "waste", "use" then membership.can?("stock.adjust")
      when "deliveries" then membership.can?("stock.adjust") || (org.feature?("purchasing") && membership.can?("purchasing.receive"))
      when "pick" then org.feature?("pick_lists") && membership.can?("picking.perform")
      when "move", "restock" then membership.can?("stock.move")
      when "checkout", "checkin" then org.feature?("checkouts") && membership.can?("checkouts.manage")
      when "find" then true
      else false
      end
    end

    def for(membership) = keys_for(membership.role, membership.organization).select { |key| available?(key, membership) }
  end
end
