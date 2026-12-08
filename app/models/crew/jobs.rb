module Crew
  # The everyday jobs a crew Home can offer as big buttons (ADR-034, ADR-067):
  # the business type's set (Organizations::Presets), less any job someone
  # can't do here (a module that's off, a permission they don't have). These
  # are the buttons, not the Jobs module.
  module Jobs
    KEYS = %w[count waste use pick deliveries move restock checkout checkin find].freeze

    module_function

    # The business type's buttons, in its order.
    def keys_for(organization) = organization.preset.crew_jobs & KEYS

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

    def for(membership) = keys_for(membership.organization).select { |key| available?(key, membership) }
  end
end
