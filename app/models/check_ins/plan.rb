module CheckIns
  # Which check-ins one organization is due now, the most useful first (ADR-098). Whether each person wants it, has
  # had one lately, or it's morning where they are is Delivery's to decide.
  class Plan
    Due = Data.define(:user, :kind, :import)

    def initialize(organization, now: Time.current)
      @org, @now = organization, now
    end

    def due
      return [] if @org.demo? || @org.deletion_scheduled_at || age > FIRST_MONTH
      [ *import, *items, *first_count, *quiet ]
    end

    private

    def age = @now - @org.created_at
    def owners(kind) = @org.owners.map { |user| Due.new(user:, kind:, import: nil) }
    def items_imports = @org.imports.where(kind: "items")
    def anything_in? = @org.items.exists? || items_imports.exists?

    # An items import that stopped, or was left before Import, a day or more ago, with none brought in since. It goes
    # to whoever started it, while they're still a member.
    def import
      stalled = items_imports.where(status: %w[uploaded validated failed], updated_at: (@now - 7.days)..(@now - 1.day)).order(:updated_at).last
      return [] if stalled.nil? || items_imports.where(status: %w[importing completed]).where(created_at: stalled.created_at..).exists?
      return [] unless @org.memberships.active.exists?(user_id: stalled.user_id)
      [ Due.new(user: stalled.user, kind: "import", import: stalled) ]
    end

    def items
      return [] if age < 2.days || anything_in?
      owners("items")
    end

    # A draft is a count nobody has started; a cancelled one doesn't count either.
    def first_count
      return [] if age < 7.days || !@org.items.exists? || @org.stock_counts.where.not(status: %w[draft voided]).exists?
      owners("first_count")
    end

    # Nothing in it, nobody else asked to help, and nobody has opened it for a week.
    def quiet
      return [] if age < 7.days || anything_in? || @org.memberships.active.count > 1 || @org.invitations.exists?
      return [] if (seen = CheckIns.last_seen(@org)) && seen > @now - 7.days
      owners("quiet")
    end
  end
end
