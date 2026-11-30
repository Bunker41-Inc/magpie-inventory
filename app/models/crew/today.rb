module Crew
  # What a crew member's Home shows (ADR-033): the counts they can do now, the
  # ones they've sent for review, stock to use up first, and what was thrown
  # out today at their places. Only places they can see.
  class Today
    USE_FIRST_DAYS = 3
    LIMIT = 8

    attr_reader :organization, :membership

    def initialize(organization:, membership:)
      @organization, @membership = organization, membership
    end

    # The store this person works at, when they're kept to one place.
    def place
      return @place if defined?(@place)
      ids = membership.allowed_location_ids
      @place = ids.one? ? organization.locations.find_by(id: ids.first) : nil
    end

    def counts_to_do
      @counts_to_do ||= counts.where(status: "in_progress").includes(:assignments)
                              .order(Arel.sql("due_on ASC NULLS LAST"), :created_at)
                              .select { |count| count.counter?(membership) }
    end

    def counts_waiting
      @counts_waiting ||= counts.where(status: "in_review").order(Arel.sql("submitted_at DESC NULLS LAST")).limit(3).to_a
    end

    # Lots with stock here that expire within a few days, or already have.
    def use_first
      return [] unless organization.feature?("lots")
      @use_first ||= StockLevel.where(organization:, location_id: location_ids).where("stock_levels.quantity > 0")
                               .joins(:lot, :item).merge(Lot.expiring_within(USE_FIRST_DAYS)).where(items: { archived_at: nil })
                               .includes(:item, :lot, :location).order("lots.expires_on", "items.name").limit(LIMIT).to_a
    end

    def wasted_today
      @wasted_today ||= waste_scope.where(created_at: Time.current.in_time_zone(organization.zone).all_day)
                                   .includes(:item, :location, stock_transaction: :user).recent.limit(LIMIT).to_a
    end

    def location_ids = @location_ids ||= membership.visible_locations.active.pluck(:id)

    private

    def counts = organization.stock_counts.visible_to(membership)
    def waste_scope = StockMovement.where(organization:, reason: organization.write_off_reasons, location_id: location_ids)
  end
end
