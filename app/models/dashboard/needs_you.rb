module Dashboard
  # What needs this person on Home (ADR-060): counts waiting for review or left too long, stock changes and orders
  # waiting for their approval, orders not sent yet, late deliveries, overdue check-outs and what's low and not on
  # order (ADR-074). Each row says how long it has waited, so nothing goes stale unnoticed. Only what this person can
  # act on, most urgent first: not their own requests while self-approval is off.
  class NeedsYou
    Row = Data.define(:key, :icon, :tone, :title, :detail, :path)

    # A count started this long ago and still open is flagged, as is one past its due date.
    STALE_COUNT_DAYS = 7

    def initialize(organization:, membership:, health:, routes:)
      @org, @membership, @health, @routes = organization, membership, health, routes
      @today = organization.zone.today
    end

    def rows = @rows ||= [ *counts_to_review, *stale_counts, stock_approvals, order_approvals, orders_to_send, late_deliveries, overdue_checkouts,
                           running_out, low_stock ].compact

    def any? = rows.any?

    # Whether anything could show as low: nothing can before an item has a minimum.
    def minimums? = @health.minimums?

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
      waiting = @org.adjustment_requests.awaiting_approval_by(@membership)
      count = waiting.count
      return if count.zero?
      Row.new("stock_approvals", "shield", :accent, "#{count} stock #{count == 1 ? 'change' : 'changes'} waiting for approval",
              "Oldest from #{ago(waiting.minimum(:created_at))}", routes.adjustment_requests_path)
    end

    def order_approvals
      return unless @org.feature?("purchasing") && can?("purchasing.approve")
      waiting = @org.purchase_orders.awaiting_approval_by(@membership)
      count = waiting.count
      return if count.zero?
      Row.new("order_approvals", "cart", :accent, "#{count} purchase #{count == 1 ? 'order' : 'orders'} waiting for approval",
              "Oldest sent #{ago(waiting.minimum(:submitted_at) || waiting.minimum(:created_at))}", routes.purchase_orders_path(status: "pending_approval"))
    end

    # Drafts and approved orders: made (often from What to reorder, which then stops listing what's in them) but not
    # sent to the vendor yet.
    def orders_to_send
      return unless @org.feature?("purchasing") && can?("purchasing.manage")
      waiting = @org.purchase_orders.where(status: %w[draft approved])
      by_status = waiting.group(:status).count
      count = by_status.values.sum
      return if count.zero?
      parts = [ ("#{by_status['draft']} #{by_status['draft'] == 1 ? 'draft' : 'drafts'}" if by_status["draft"]), ("#{by_status['approved']} approved" if by_status["approved"]) ].compact
      Row.new("orders_to_send", "cart", :accent, "#{count} purchase #{count == 1 ? 'order' : 'orders'} not sent yet",
              "#{parts.to_sentence} · oldest made #{ago(waiting.minimum(:created_at))}",
              routes.purchase_orders_path(status: (by_status.keys.one? ? by_status.keys.first : nil)))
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
              "Oldest due #{date(@org.checkouts.overdue.minimum(:due_at).in_time_zone.to_date)}", routes.checkouts_path(tab: "overdue"))
    end

    # Items that will run out, at the rate they're used, before the next delivery on order or an order placed today could
    # arrive (Inventory::Forecast, ADR-078). For the people who order or set minimums.
    def running_out
      return unless can?("items.manage") || (@org.feature?("purchasing") && can?("purchasing.manage"))
      shortfalls = Inventory::Forecast.new(@org).running_out_before_delivery
      return if shortfalls.empty?
      first, count = shortfalls.first, shortfalls.size
      arrives = first.order&.expected_on ? "#{first.order.reference} is due #{date(first.arrives_on)}" : "ordered today, more would arrive around #{date(first.arrives_on)}"
      Row.new("running_out", "clock", :warning, "#{count} #{count == 1 ? 'item' : 'items'} will run out before more can arrive",
              "#{first.item.name} runs out around #{date(first.runs_out_on)}; #{arrives}", routes.items_path(runs_out: "delivery", sort: "runs_out"))
    end

    # Low or out and not on order: what What to reorder lists. What's on order already is said, not counted.
    def low_stock
      low, out, on_order = @health.counts.values_at("low", "out", "on_order")
      return if (low + out).zero?
      parts = [ ("#{number(low)} low" if low.positive?), ("#{number(out)} out of stock" if out.positive?) ].compact
      detail = if @org.feature?("purchasing")
        [ "At or below a minimum, even with what's on order", ("#{number(on_order)} more already on order" if on_order.positive?) ].compact.join(" · ")
      else
        "At or below a minimum, for all locations or one"
      end
      Row.new("low_stock", "package", (out.positive? ? :danger : :warning), "#{parts.join(' and ')}", detail, routes.items_path(stock: "at_risk"))
    end

    def number(value) = ActiveSupport::NumberHelper.number_to_delimited(value)
  end
end
