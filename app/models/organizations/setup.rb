module Organizations
  # Creates an organization for a user with sensible starting structure.
  # Starter templates (Organizations::Presets) only create empty structure (locations, categories,
  # units) — never stock. Sample data is only ever added to a separate,
  # clearly-labelled demo organization.
  class Setup
    attr_reader :organization

    def self.call(**) = new(**).call

    # main_place: the first place's name, the organization's own unless given (sample data keeps its "Shop"), or false
    # where a seed builds every place itself.
    def initialize(user:, name:, use_case: nil, starter: true, currency: "USD", time_zone: nil, main_place: nil)
      @user, @name, @use_case, @starter, @currency = user, name, use_case.presence, starter, currency
      @main_place = main_place.nil? ? name : main_place
      zone = time_zone.presence || user.time_zone.presence
      @time_zone = zone && ActiveSupport::TimeZone[zone] ? zone : "UTC"
    end

    def call
      ActiveRecord::Base.transaction do
        @organization = Organization.create!(name: @name, use_case: @use_case, currency: @currency, time_zone: @time_zone,
                                             features: Organization::STARTER_FEATURES.fetch(@use_case.to_s, []))
        @organization.memberships.create!(user: @user, role: @organization.role_for(:owner))
        Unit::DEFAULTS.each { |attrs| @organization.units.create!(attrs) }
        create_places
        @organization.categories.create!(Organizations::Presets.fetch(@use_case).categories.map { |name| { name: } }) if @starter
        @user.update_column(:last_organization_id, @organization.id)
        AuditEvent.record("organization.created", organization: @organization, user: @user, auditable: @organization,
                          data: { use_case: @use_case, starter: @starter })
      end
      @organization
    end

    private

    # Every organization starts with a place named after it (ADR-072), with the business type's example places
    # inside it or beside it when they were asked for.
    def create_places
      places = if @main_place then Organizations::Presets.starting_places(@use_case, name: @main_place.to_s.strip.first(100), examples: @starter)
      elsif @starter then Organizations::Presets.fetch(@use_case).places
      else []
      end
      places.each { |spec| create_location(spec, nil) }
    end

    def create_location((name, kind, children), parent)
      location = @organization.locations.create!(name:, kind:, parent:)
      Array(children).each { |child| create_location(child, location) }
    end
  end
end
