module Counts
  # Creates (and starts) a count from a recurring template. Cycle templates
  # choose the `cycle_size` stock levels counted longest ago (never-counted first).
  class FromTemplate
    def self.call(template) = new(template).call

    def initialize(template)
      @template = template
      @org = template.organization
    end

    def call
      actor = actor_membership or return nil
      scope = @template.scope.dup
      scope["item_ids"] = cycle_item_ids if @template.cycle?
      count = nil
      StockCount.transaction do
        count = @org.stock_counts.create!(name: "#{@template.name} – #{Date.current.to_fs(:long)}", count_type: @template.cycle? ? "cycle" : @template.count_type,
                                          scope:, blind: @template.blind, count_template: @template, created_by: actor.user,
                                          due_on: Date.current + 7)
        User.where(id: @template.assignee_user_ids).find_each do |user|
          count.assignments.create!(organization: @org, user:) if user.member_of?(@org)
        end
        Start.call(count:, actor:)
        @template.advance!
      end
      count
    end

    private

    # Runs as the template's creator if still allowed, otherwise any owner.
    def actor_membership
      creator = @template.created_by&.membership_for(@org)
      return creator if creator&.can?("counts.manage")
      @org.memberships.active.joins(:role).find_by(roles: { key: "owner" })
    end

    def cycle_item_ids
      levels = StockLevel.joins(:item).merge(Item.active).where(organization: @org).where.not(quantity: 0)
      levels = levels.where(location_id: @org.locations.where("id IN (:ids) OR ancestor_ids && ARRAY[:ids]::bigint[]", ids: Array(@template.scope["location_ids"])).select(:id)) if Array(@template.scope["location_ids"]).any?
      levels.order(Arel.sql("stock_levels.last_counted_at ASC NULLS FIRST"), :item_id).limit(@template.cycle_size).pluck(:item_id).uniq
    end
  end
end
