module Inventory
  # What an approver sees beside a stock change waiting for them (ADR-079): who asked and their role, what the change is
  # worth and which limit it's over, the item's last count at that place and its recent changes there, and how this
  # person's recent requests went. Read from Magpie's own records when the page opens.
  class ApprovalContext
    RECENT_CHANGES = 5
    TRACK_RECORD = 10

    Count = Data.define(:count, :counted, :variance, :completed_at)

    def initialize(request)
      @request = request
      @org = request.organization
    end

    def role_name = @org.memberships.includes(:role).find_by(user_id: @request.requested_by_id)&.role&.name

    def unit_cost = @request.item.cost
    def value = AdjustmentApproval.value(@request.quantity_change, @request.item)

    # Which of the organization's limits the change is over, in words, or nil when every change needs approval. The
    # money limit only for people who see costs.
    def limits(costs: true)
      units, money = @org.adjustment_approval_threshold, (@org.adjustment_approval_value_threshold if costs)
      change = @request.quantity_change.abs
      over = []
      over << "more than #{Quantity.to_api(units)} units" if units && change > units
      over << "worth more than #{Money.format(money, @org.currency)}" if money && value && value > money
      over << "has no cost, so it can't be judged in money" if money && value.nil? && units.nil?
      over.presence
    end

    # The last completed count of this item at this place: what was counted, and how far off it was.
    def last_count
      return @last_count if defined?(@last_count)
      line = StockCountLine.joins(:stock_count).where(organization_id: @org.id, item_id: @request.item_id, location_id: @request.location_id)
                           .where(stock_counts: { status: "completed" }).where.not(counted_quantity: nil)
                           .order("stock_counts.completed_at DESC").includes(:stock_count).first
      @last_count = line && Count.new(count: line.stock_count, counted: line.counted_quantity, variance: line.variance, completed_at: line.stock_count.completed_at)
    end

    # The latest changes to this item at this place, newest first, with who made them.
    def recent_changes
      @recent_changes ||= StockMovement.where(organization_id: @org.id, item_id: @request.item_id, location_id: @request.location_id)
                                       .recent.includes(stock_transaction: :user).limit(RECENT_CHANGES).to_a
    end

    # How this person's latest decided requests went: { "approved" => 8, "rejected" => 1, "cancelled" => 1 }.
    def track_record
      @track_record ||= @org.adjustment_requests.decided.where(requested_by_id: @request.requested_by_id).where.not(id: @request.id)
                            .recent.limit(TRACK_RECORD).pluck(:status).tally
    end
  end
end
