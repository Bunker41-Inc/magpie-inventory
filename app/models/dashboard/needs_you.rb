module Dashboard
  # What needs this person on Home (ADR-060): counts waiting for review or left too long, stock changes and orders
  # waiting for approval, late deliveries, overdue check-outs and pick lists, and what's low. Each row says how long
  # it has waited, so nothing goes stale unnoticed. Only what their role can act on, most urgent first.
  class NeedsYou
    Row = Data.define(:key, :icon, :tone, :title, :detail, :path)

    # A count started this long ago and still open is flagged, as is one past its due date.
    STALE_COUNT_DAYS = 7

    def initialize(organization:, membership:, health:, routes:)
      @org, @membership, @health, @routes = organization, membership, health, routes
      @today = organization.zone.today
    end

    def rows = @rows ||= [ *counts_to_review, *stale_counts, stock_approvals, order_approvals, late_deliveries, overdue_checkouts, overdue_picks, low_stock ].compact

    def any? = rows.any?

    private

    attr_reader :routes

    def can?(permission) = @membership.can?(permission)
    def ago(time) = "#{ActionController::Base.helpers.time_ago_in_words(time)} ago"
    def date(day) = day.strftime(day.year == @today.year ? "%b %-d" : "%b %-d, %Y")

    def counts = @org.stock_counts.visible_to(@membership)

    def counts_to_review
      return [] unless can?("counts.approve")
      counts.where(status: "in_review").order(:submitted_at).limit(3).map do |count|
        Row.new("count_review", "clipboard-check", :accent, "Review #{count.name}",
                "Counting finished #{ago(count.submitted_at || count.updated_at)}: #{count.counted_lines_count} of #{count.lines_count} counted",
                routes.review_stock_count_path(count))
      end
    end

    # Open counts this person can count or run that were started a week ago or more, or are past due.
    def stale_counts
      return [] unless %w[counts.perform counts.manage].any? { |p| can?(p) }
      since = STALE_COUNT_DAYS.days.ago
      counts.where(status: "in_progress").where("stock_counts.started_at < :since OR stock_counts.due_on < :today", since:, today: @today)
            .order(:started_at).limit(3).map do |count|
        late = count.due_on && count.due_on < @today
        Row.new("count_stale", "calendar", :warning, "#{count.name} is still open",
                "#{late ? "Was due #{date(count.due_on)}" : "Started #{ago(count.started_at || count.created_at)}"} · #{count.counted_lines_count} of #{count.lines_count} counted",
                routes.stock_count_path(count))
      end
    end

    def stock_approvals
      return unless can?(Inventory::AdjustmentApproval::PERMISSION)
      waiting = @org.adjustment_requests.pending.visible_to(@membership)
      count = waiting.count
      return if count.zero?
      Row.new("stock_approvals", "shield", :accent, "#{count} stock #{count == 1 ? 'change' : 'changes'} waiting for approval",
              "Oldest from #{ago(waiting.minimum(:created_at))}", routes.adjustment_requests_path)
    end

    def order_approvals
      return unless @org.feature?("purchasing") && can?("purchasing.approve")
      waiting = @org.purchase_orders.where(status: "pending_approval")
      count = waiting.count
      return if count.zero?
      Row.new("order_approvals", "cart", :accent, "#{count} purchase #{count == 1 ? 'order' : 'orders'} waiting for approval",
              "Oldest sent #{ago(waiting.minimum(:submitted_at) || waiting.minimum(:created_at))}", routes.purchase_orders_path(status: "pending_approval"))
    end

    def late_deliveries
      return unless @org.feature?("purchasing") && can?("purchasing.receive")
      late = @org.purchase_orders.late(@today)
      count = late.count
      return if count.zero?
      oldest = late.order(:expected_on).includes(:vendor).first
      Row.new("late_deliveries", "truck", :warning, "#{count} #{count == 1 ? 'delivery is' : 'deliveries are'} late",
              "#{oldest.reference} from #{oldest.vendor.name} was expected #{date(oldest.expected_on)}", routes.purchase_orders_path(status: "late"))
    end

    def overdue_checkouts
      return unless @org.feature?("checkouts")
      count = @org.checkouts.overdue.count
      return if count.zero?
      Row.new("overdue_checkouts", "log-out", :warning, "#{count} #{count == 1 ? 'check-out is' : 'check-outs are'} overdue",
              "Oldest due #{date(@org.checkouts.overdue.minimum(:due_at).in_time_zone(@org.zone).to_date)}", routes.checkouts_path(tab: "overdue"))
    end

    def overdue_picks
      return unless @org.feature?("pick_lists")
      late = @org.pick_lists.overdue(@today)
      count = late.count
      return if count.zero?
      Row.new("overdue_picks", "list-checks", :warning, "#{count} pick #{count == 1 ? 'list is' : 'lists are'} past due",
              "Oldest due #{date(late.minimum(:due_on))}", routes.pick_lists_path)
    end

    def low_stock
      low, out = @health.counts.values_at("low", "out")
      return if (low + out).zero?
      parts = [ ("#{number(low)} low" if low.positive?), ("#{number(out)} out of stock" if out.positive?) ].compact
      Row.new("low_stock", "package", (out.positive? ? :danger : :warning), "#{parts.join(' and ')}",
              "At or below a minimum, for all locations or one", routes.items_path(stock: "at_risk"))
    end

    def number(value) = ActiveSupport::NumberHelper.number_to_delimited(value)
  end
end
