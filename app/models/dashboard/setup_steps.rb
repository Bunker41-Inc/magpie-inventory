module Dashboard
  # The short setup checklist on Home: places, items (or an import), someone to help and labels. Each step stays
  # until it's done or someone skips it, and only the steps this person's role can do are shown. Both are kept for
  # the whole organization (settings "setup_done" and "setup_skipped"): setting up is one job, whoever does it, and a
  # step done once isn't looked up again.
  class SetupSteps
    Step = Data.define(:key, :icon, :label, :hint, :path, :more, :done)

    KEYS = %w[places items invite labels].freeze
    MAX_LABELLED_PLACES = 200

    def self.skip(organization, key)
      return unless KEYS.include?(key.to_s)
      store(organization, "setup_skipped", Array(organization.settings["setup_skipped"]) | [ key.to_s ])
    end

    # Only its own key, so a settings change saved at the same moment isn't undone.
    def self.store(organization, key, list)
      Organization.where(id: organization.id).update_all([ "settings = jsonb_set(settings, ?, ?::jsonb)", "{#{key}}", list.to_json ])
      organization.settings = organization.settings.merge(key => list)
      organization.clear_attribute_changes([ :settings ])
    end

    def initialize(organization:, membership:, routes:)
      @org, @membership, @routes = organization, membership, routes
      @done = Array(organization.settings["setup_done"])
      @skipped = Array(organization.settings["setup_skipped"])
    end

    # The steps this person can do, or nil once each is done or skipped. Done ones stay, ticked, while any are left.
    def steps
      @steps ||= begin
        shown = KEYS.reject { |key| @skipped.include?(key) }.filter_map { |key| send(key) }
        remember(shown.select(&:done).map(&:key))
        shown.all?(&:done) ? nil : shown
      end
    end

    private

    attr_reader :routes

    def can?(permission) = @membership.can?(permission)
    def done?(key) = @done.include?(key) || yield

    def remember(keys)
      self.class.store(@org, "setup_done", @done | keys) if (keys - @done).any?
    end

    # Every organization starts with one, named after it (ADR-072): the step is done once there's somewhere else.
    def places
      return unless can?("locations.manage")
      done = done?("places") { @org.locations.active.count > 1 }
      Step.new(key: "places", icon: "map-pin", label: "Add your places", path: (routes.new_location_path unless done), more: nil, done:,
               hint: ("Vans, rooms, shelves. Everything is at #{@org.main_location&.name || 'one place'} for now." unless done))
    end

    def items
      return unless can?("items.manage")
      done = done?("items") { @org.items.exists? }
      import = [ "Or import a list", routes.new_import_path ] if can?("data.import") && !done
      Step.new(key: "items", icon: "package", label: "Add your items", path: (routes.new_item_path unless done), more: import, done:,
               hint: ("Codes you scan while counting are added too, once named." unless done))
    end

    def invite
      return unless can?("members.manage")
      done = done?("invite") { @org.memberships.count > 1 || @org.invitations.pending.exists? }
      Step.new(key: "invite", icon: "users", label: "Invite someone to help", path: (routes.new_settings_invitation_path unless done), more: nil, done:,
               hint: ("Counting goes faster with two." unless done))
    end

    # Place labels first: scanning one while counting says where you are. Without places to manage, item labels,
    # chosen on Items.
    def labels
      return unless can?("locations.manage") || can?("items.manage")
      done = done?("labels") { AuditEvent.where(organization: @org, action: "labels.printed").exists? }
      path = if done then nil
      elsif can?("locations.manage") then routes.new_labels_path(location_ids: @org.locations.active.ordered.limit(MAX_LABELLED_PLACES).ids)
      else routes.items_path
      end
      Step.new(key: "labels", icon: "printer", label: "Print labels", path:, more: nil, done:,
               hint: ("For shelves and bins: scan one when you count there." unless done))
    end
  end
end
