# What a person did lately on the stock screens, read back from the ledger (ADR-075): the job reference they used last
# today, the places they used lately, where they last took an item from and where they last moved something to, and how
# much of an item they usually use or write off (ADR-080). It's kept nowhere else, so it's the same on every device,
# after signing in again and once changes made offline arrive. A change an approver applied is the requester's, not the
# approver's, so those don't count here.
class StockHabits
  RECENT_DAYS = 30
  RECENT_PLACES = 5
  # A usual amount is the most common of this person's last USUAL_LAST uses (or write-offs) of an item, within USUAL_DAYS.
  USUAL_DAYS = 90
  USUAL_LAST = 10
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

  # The items this person changed stock of in the last RECENT_DAYS, with when they last did (item_id, used_at), not
  # counting counts and corrections of them: search puts these first among equally good matches (ADR-080). A relation to
  # join, so a search stays one query.
  def recent_items
    since = RECENT_DAYS.days.ago
    own_movements(since:).where(created_at: since..).where.not(reason: %w[count_adjustment reversal])
                         .group(:item_id).select("stock_movements.item_id, MAX(stock_movements.created_at) AS used_at")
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

  # How much of this item this person usually takes for `reasons` (%w[usage], or the write-off reasons): the most common
  # amount of their last USUAL_LAST, the latest winning a tie. Their own changes, and their requests waiting for or given
  # approval; not a kit's lines (a kit has its own amounts), nor anything undone. Nil without any.
  def usual_quantity(item, reasons)
    (@usual ||= {})[[ item.id, reasons ]] ||= self.class.most_common(usual_amounts(reasons, item_id: item.id)[item.id])
  end

  # { item_id => usual amount } for every item this person used for `reasons` lately, leaving out a usual of 1 (where the
  # screens start anyway): what the device's copy carries for the offline screens.
  def usual_quantities(reasons)
    usual_amounts(reasons).transform_values { |amounts| self.class.most_common(amounts) }.reject { |_, amount| amount == 1 }
  end

  # The most common amount, newest first in `amounts`, so the latest wins a tie.
  def self.most_common(amounts)
    return nil if amounts.blank?
    counts = amounts.tally
    top = counts.values.max
    amounts.find { |amount| counts[amount] == top }
  end

  private

  # { item_id => [amount, ...] }, newest first, at most USUAL_LAST each: removals for `reasons` from this person's own
  # changes, and from their requests (pending or approved; an approved one's change is the approver's transaction, which
  # own_transactions leaves out, so nothing counts twice).
  def usual_amounts(reasons, item_id: nil)
    since = USUAL_DAYS.days.ago
    reversed = StockTransaction.where(organization_id: @organization.id).where.not(reversal_of_id: nil).select(:reversal_of_id)
    transactions = own_transactions.where(created_at: since..).where.not(id: reversed).where.not("stock_transactions.idempotency_key LIKE 'use-kit:%'")
    taken = StockMovement.where(organization_id: @organization.id, reason: reasons, stock_transaction_id: transactions.select(:id))
                         .where("stock_movements.quantity_delta < 0").where(created_at: since..)
    taken = taken.where(item_id:) if item_id
    asked = AdjustmentRequest.where(organization_id: @organization.id, requested_by_id: @membership.user_id, reason: reasons, status: %w[pending approved], change: "remove",
                                    created_at: since..).where.not("adjustment_requests.idempotency_key LIKE 'use-kit:%'")
    asked = asked.where(item_id:) if item_id
    rows = latest(taken, "-stock_movements.quantity_delta", "stock_movements") + latest(asked, "adjustment_requests.quantity", "adjustment_requests")
    rows.group_by(&:first).transform_values do |list|
      list.sort_by { |_, _, at| at }.reverse.first(USUAL_LAST).map { |_, amount, _| amount.to_d }
    end
  end

  # [item_id, amount, created_at] of the latest USUAL_LAST rows of each item.
  def latest(relation, amount, table)
    numbered = relation.select("#{table}.item_id, #{amount} AS amount, #{table}.created_at",
                               "row_number() OVER (PARTITION BY #{table}.item_id ORDER BY #{table}.created_at DESC, #{table}.id DESC) AS n")
    ActiveRecord::Base.connection.select_all("SELECT item_id, amount, created_at FROM (#{numbered.to_sql}) latest WHERE n <= #{USUAL_LAST}").cast_values
  end

  def own_transactions
    StockTransaction.where(organization_id: @organization.id, user_id: @membership.user_id)
                    .where("stock_transactions.source_type IS DISTINCT FROM 'AdjustmentRequest'")
  end

  def own_movements(since: nil)
    transactions = since ? own_transactions.where(created_at: since..) : own_transactions
    StockMovement.where(organization_id: @organization.id, stock_transaction_id: transactions.select(:id))
  end
end
