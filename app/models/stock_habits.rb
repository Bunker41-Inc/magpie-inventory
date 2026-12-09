# What a person did lately on the stock screens, read back from the ledger (ADR-075): the job reference they used last
# today, the places they used lately, where they last took an item from and where they last moved something to. It's
# kept nowhere else, so it's the same on every device, after signing in again and once changes made offline arrive.
# A change an approver applied is the requester's, not the approver's, so those don't count here.
class StockHabits
  RECENT_DAYS = 30
  RECENT_PLACES = 5
  # Stock taken out of a place, as opposed to a count or a correction.
  TAKEN = %w[usage transfer_out checkout damage loss expired spoiled spilled made_wrong].freeze
  # What Use stock records: the job reference goes with these.
  USES = %w[usage return].freeze

  def initialize(membership)
    @membership = membership
    @organization = membership.organization
  end

  # The work order or RO number on this person's last use of stock today (used, or brought back), on the organization's
  # day: a technician logs several parts for one job and types it once. Blank when they cleared it last time. Includes
  # changes still waiting for approval.
  def job_reference_today
    day = @organization.zone.now.all_day
    uses = StockMovement.where(organization_id: @organization.id, reason: USES, created_at: day).select(:stock_transaction_id)
    used = own_transactions.where(created_at: day, id: uses).order(created_at: :desc).pick(:job_reference, :created_at)
    asked = AdjustmentRequest.where(organization_id: @organization.id, requested_by_id: @membership.user_id, created_at: day, reason: USES)
                             .order(created_at: :desc).pick(:job_reference, :created_at)
    [ used, asked ].compact.max_by(&:last)&.first
  end

  # When today's reference stops being offered: the end of the organization's day (for the device's copy).
  def job_reference_until = @organization.zone.now.end_of_day

  # The places this person changed stock at lately, most recent first.
  def recent_place_ids
    @recent_place_ids ||= begin
      since = RECENT_DAYS.days.ago
      own_movements(since:).where(created_at: since..).where.not(reason: %w[count_adjustment reversal])
                           .group(:location_id).order(Arel.sql("MAX(stock_movements.created_at) DESC")).limit(RECENT_PLACES)
                           .pluck(:location_id)
    end
  end

  # Where this person last took this item from.
  def last_taken_from(item)
    own_movements.where(item_id: item.id, reason: TAKEN).where("stock_movements.quantity_delta < 0")
                 .order(created_at: :desc).pick(:location_id)
  end

  # Where this person last moved something to, any item: the van they're restocking, the bay they're staging for.
  def last_destination_id
    transfer = own_transactions.where(kind: "transfer").order(created_at: :desc).pick(:id)
    transfer && StockMovement.where(organization_id: @organization.id, stock_transaction_id: transfer, reason: "transfer_in").pick(:location_id)
  end

  private

  def own_transactions
    StockTransaction.where(organization_id: @organization.id, user_id: @membership.user_id)
                    .where("stock_transactions.source_type IS DISTINCT FROM 'AdjustmentRequest'")
  end

  def own_movements(since: nil)
    transactions = since ? own_transactions.where(created_at: since..) : own_transactions
    StockMovement.where(organization_id: @organization.id, stock_transaction_id: transactions.select(:id))
  end
end
