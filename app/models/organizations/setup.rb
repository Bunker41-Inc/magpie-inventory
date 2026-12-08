module Organizations
  # Creates an organization for a user with sensible starting structure.
  # Starter templates (Organizations::Presets) only create empty structure (locations, categories,
  # units) — never stock. Sample data is only ever added to a separate,
  # clearly-labelled demo organization.
  class Setup
    attr_reader :organization

    def self.call(**) = new(**).call

    def initialize(user:, name:, use_case: nil, starter: true, currency: "USD", time_zone: nil)
      @user, @name, @use_case, @starter, @currency = user, name, use_case.presence, starter, currency
      zone = time_zone.presence || user.time_zone.presence
      @time_zone = zone && ActiveSupport::TimeZone[zone] ? zone : "UTC"
    end

    def call
      ActiveRecord::Base.transaction do
        @organization = Organization.create!(name: @name, use_case: @use_case, currency: @currency, time_zone: @time_zone,
                                             features: Organization::STARTER_FEATURES.fetch(@use_case.to_s, []))
        @organization.memberships.create!(user: @user, role: @organization.role_for(:owner))
        Unit::DEFAULTS.each { |attrs| @organization.units.create!(attrs) }
        apply_template if @starter
        @user.update_column(:last_organization_id, @organization.id)
        AuditEvent.record("organization.created", organization: @organization, user: @user, auditable: @organization,
                          data: { use_case: @use_case, starter: @starter })
      end
      @organization
    end

    private

    def apply_template
      preset = Organizations::Presets.fetch(@use_case)
      preset.places.each { |spec| create_location(spec, nil) }
      preset.categories.each { |name| @organization.categories.create!(name:) }
    end

    def create_location((name, kind, children), parent)
      location = @organization.locations.create!(name:, kind:, parent:)
      Array(children).each { |child| create_location(child, location) }
    end
  end
end
