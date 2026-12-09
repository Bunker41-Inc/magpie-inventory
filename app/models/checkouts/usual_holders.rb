module Checkouts
  # Who usually takes a tool (ADR-080): the people it went out to most in the last DAYS days (the latest first among
  # equals), offered as one-tap choices on Check out, online and offline. As the form names them: "user:5" for someone
  # on the team, "person:12" for anyone else. Not the person checking it out (choosing yourself is usually a mistake, and
  # the form says so when it happens), nor anyone archived or no longer on the team; a check-out that was undone doesn't
  # count.
  class UsualHolders
    DAYS = 180
    LIMIT = 3
    # The items whose usual holders a device keeps for checking out offline: those checked out most recently.
    OFFLINE_ITEMS = 500

    Holder = Data.define(:key, :name)

    def initialize(organization, except_user: nil)
      @org = organization
      @except_user = except_user
    end

    # [Holder] for one item, most often first.
    def for(item) = holders(ranked(checkouts.where(item_id: item.id)).values.first || [])

    # { item_id => [key, ...] } for the items checked out most recently, for the device's check-out screen.
    def by_item
      recent = checkouts.group(:item_id).order(Arel.sql("MAX(checkouts.checked_out_at) DESC")).limit(OFFLINE_ITEMS).select(:item_id)
      by_item = ranked(checkouts.where(item_id: recent))
      load_people(by_item.values.flatten.uniq)
      by_item.transform_values { |ids| holders(ids).map(&:key) }.reject { |_, keys| keys.empty? }
    end

    private

    def checkouts = @org.checkouts.where(checked_out_at: DAYS.days.ago..).where.not(status: "undone")

    # { item_id => [person_id, ...] }, each item's most often first, then the latest.
    def ranked(scope)
      rows = scope.group(:item_id, :person_id).pluck(:item_id, :person_id, Arel.sql("COUNT(*)"), Arel.sql("MAX(checkouts.checked_out_at)"))
      rows.group_by(&:first).transform_values do |list|
        list.sort_by { |_, person_id, count, last| [ -count, -last.to_f, person_id ] }.map(&:second)
      end
    end

    def holders(person_ids)
      load_people(person_ids)
      person_ids.lazy.filter_map { |id| holder(people[id]) }.first(LIMIT)
    end

    def load_people(ids)
      missing = ids - people.keys
      people.merge!(@org.people.where(id: missing).index_by(&:id)) if missing.any?
    end

    def holder(person)
      return nil if person.nil? || person.archived?
      if person.user_id
        user = members[person.user_id]
        return nil if user.nil? || user.id == @except_user&.id
        Holder.new("user:#{user.id}", user.name)
      else
        Holder.new("person:#{person.id}", person.name)
      end
    end

    def people = @people ||= {}

    def members = @members ||= @org.memberships.active.includes(:user).to_h { |membership| [ membership.user_id, membership.user ] }
  end
end
