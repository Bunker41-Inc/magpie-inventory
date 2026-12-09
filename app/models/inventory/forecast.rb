module Inventory
  # How long stock lasts, worked out from Magpie's own records only (ADR-078: plain arithmetic on the ledger, no AI
  # services or outside predictions).
  #
  # Usage is stock that left and isn't coming back: used or sold, picked (before pick lists went), thrown out, damaged
  # or lost, and check-outs marked lost; stock brought back (Use stock's Brought back, a refund in a sales import) counts
  # against it. Counts, corrections, moves between your own places, deliveries, imports and stock found aren't usage,
  # and a change that was undone or reversed isn't either. Each item's rate is a daily average over the last
  # WINDOW_DAYS (or since the item's first record, if that's later), each use weighted by how recent it is (it counts
  # half as much every HALF_LIFE_DAYS), so the last few weeks matter most. With less than MIN_HISTORY_DAYS of history
  # or fewer than MIN_USES uses there's no rate: "not enough history yet", never a guess. Places with their own minimum
  # get a rate of their own, from use there and in places inside them.
  #
  # Rates are kept in usage_rates (UsageRate), worked out in one SQL statement per organization (refresh!): every
  # night (UsageRatesJob) and for the items a use, a write-off or a reversal touched, so sorting 30,000 items by when
  # they run out is a join, not a calculation. Days left are worked out when read, from what's on hand then.
  class Forecast
    WINDOW_DAYS = 90
    HALF_LIFE_DAYS = 28
    MIN_HISTORY_DAYS = 14
    MIN_USES = 3
    # Seasonality: the same SEASON_DAYS a year ago, said only when that was SEASON_RATIO times the recent rate or more.
    SEASON_DAYS = 28
    SEASON_RATIO = 2
    # Suggested minimum: enough for the lead time plus SAFETY_DAYS; suggested reorder amount: REORDER_DAYS of use.
    SAFETY_DAYS = 7
    REORDER_DAYS = 28
    # The lead time assumed when a vendor has none typed or learned, or the item has no vendor.
    DEFAULT_LEAD_DAYS = 7
    # A minimum is stale when it's under half or over twice what usage suggests, and STALE_GAP or more off.
    STALE_RATIO = 2
    STALE_GAP = 2
    # Ledger reasons that are usage. "return" in anything but a check-in is stock brought back, and counts against it.
    USED = %w[usage pick damage loss expired spoiled spilled made_wrong].freeze
    BROUGHT_BACK = "return".freeze
    # What makes a stock change worth working an item's rate out again (the ledger's payload, ADR-078).
    CHANGES_RATE = (USED + [ BROUGHT_BACK, "reversal" ]).freeze
    LOCK = 7_801_078 # pg_advisory_xact_lock key, with the organization's id: one refresh at a time per organization

    # One item's (or place's) outlook. rate: its UsageRate (nil when nothing was used); on_hand: there now.
    Outlook = Data.define(:item, :location, :rate, :on_hand, :today) do
      def known? = rate.present? && rate.known?
      def daily_rate = rate&.daily_rate
      def days_left = known? ? rate.days_left(on_hand) : nil
      def runs_out_on = days_left && today + days_left
      def out? = on_hand <= 0
      def seasonal_ratio = rate&.seasonal_ratio
    end

    # A minimum (and usual reorder amount) usage suggests, for the item (location nil) or a place with its own minimum.
    # current_minimum nil: it has none yet; otherwise it's stale (far from this).
    Suggestion = Data.define(:item, :location, :rate, :lead, :minimum, :reorder_quantity, :current_minimum, :current_reorder) do
      def key = [ item.id, location&.id ].join("-")
      def new? = current_minimum.nil?
      # The minimum set is under what usage suggests (risk of running out), or over it (more stock than needed).
      def too_low? = !new? && current_minimum < minimum
      def too_high? = !new? && current_minimum > minimum
      def kind = new? ? "new" : (too_low? ? "low" : "high")
      def daily_rate = rate.daily_rate
    end

    # An item that will run out before more could arrive: the soonest open order's expected date, else an order placed
    # today after the vendor's lead time.
    Shortfall = Data.define(:item, :rate, :runs_out_on, :arrives_on, :order, :lead)

    # Works the rates out again from the ledger: for these items, or (item_ids nil) every item in the organization.
    def self.refresh!(organization, item_ids: nil, now: Time.current)
      ids = item_ids && Array(item_ids).compact.map(&:to_i).uniq
      return if ids&.empty?
      now = now.utc.floor(6) # one reading of the clock for the whole refresh, as the database keeps it
      binds = { org: organization.id, now:, since: now - WINDOW_DAYS.days, ly_from: now - 365.days, ly_to: now - 365.days + SEASON_DAYS.days,
                window: WINDOW_DAYS, half_life: HALF_LIFE_DAYS, min_history: MIN_HISTORY_DAYS, min_uses: MIN_USES, used: USED,
                brought_back: BROUGHT_BACK, all: ids.nil?, ids: ids.presence || [ 0 ] }
      UsageRate.transaction do
        UsageRate.connection.execute(UsageRate.sanitize_sql_array([ "SELECT pg_advisory_xact_lock(?, ?)", LOCK, organization.id ]))
        UsageRate.connection.exec_update(UsageRate.sanitize_sql_array([ REFRESH_SQL, binds ]))
        gone = UsageRate.where(organization_id: organization.id).where.not(computed_at: now)
        (ids ? gone.where(item_id: ids) : gone).delete_all
      end
    end

    # Ages in days from :now, the weight of each use, and the weighted days of history (the same weights over the span),
    # so a steady 2 a day comes out as 2 a day however long the history.
    REFRESH_SQL = <<~SQL.squish.freeze
      WITH events AS (
        SELECT m.item_id, m.location_id, m.created_at AS at, -m.quantity_delta AS qty
        FROM stock_movements m
        JOIN stock_transactions t ON t.organization_id = m.organization_id AND t.id = m.stock_transaction_id
        WHERE m.organization_id = :org
          AND ((m.created_at >= :since AND m.created_at <= :now) OR (m.created_at >= :ly_from AND m.created_at < :ly_to))
          AND (m.reason IN (:used) OR (m.reason = :brought_back AND t.kind <> 'return'))
          AND NOT EXISTS (SELECT 1 FROM stock_transactions r WHERE r.organization_id = m.organization_id AND r.reversal_of_id = m.stock_transaction_id)
          AND (:all OR m.item_id IN (:ids))
        UNION ALL
        SELECT c.item_id, c.location_id, c.checked_out_at, cr.quantity
        FROM checkout_returns cr
        JOIN checkouts c ON c.organization_id = cr.organization_id AND c.id = cr.checkout_id
        WHERE cr.organization_id = :org AND cr.outcome = 'lost'
          AND ((c.checked_out_at >= :since AND c.checked_out_at <= :now) OR (c.checked_out_at >= :ly_from AND c.checked_out_at < :ly_to))
          AND (:all OR c.item_id IN (:ids))
      ), scoped AS (
        SELECT e.item_id, NULL::bigint AS location_id, e.at, e.qty FROM events e
        UNION ALL
        SELECT rl.item_id, rl.location_id, e.at, e.qty
        FROM reorder_levels rl
        JOIN events e ON e.item_id = rl.item_id
        JOIN locations sub ON sub.organization_id = rl.organization_id AND sub.id = e.location_id
        WHERE rl.organization_id = :org AND (sub.id = rl.location_id OR rl.location_id = ANY(sub.ancestor_ids))
      ), totals AS (
        SELECT item_id, location_id,
               COALESCE(SUM(qty) FILTER (WHERE at >= :since), 0) AS used,
               COUNT(*) FILTER (WHERE at >= :since AND qty > 0) AS uses,
               COALESCE(SUM(qty * EXP(-LN(2) * EXTRACT(EPOCH FROM (CAST(:now AS timestamp) - at)) / 86400.0 / :half_life)) FILTER (WHERE at >= :since), 0) AS weighted,
               MAX(at) FILTER (WHERE at >= :since AND qty > 0) AS last_used_at,
               COALESCE(SUM(qty) FILTER (WHERE at < :since), 0) AS ly_used,
               COUNT(*) FILTER (WHERE at < :since AND qty > 0) AS ly_uses
        FROM scoped GROUP BY item_id, location_id
      ), spans AS (
        SELECT t.*, starts.started_at <= :ly_from AS year_of_history,
               GREATEST(0, LEAST(:window, EXTRACT(EPOCH FROM (CAST(:now AS timestamp) - starts.started_at)) / 86400.0)) AS span
        FROM totals t
        JOIN items i ON i.organization_id = :org AND i.id = t.item_id
        LEFT JOIN locations l ON l.organization_id = :org AND l.id = t.location_id
        CROSS JOIN LATERAL (
          SELECT GREATEST(LEAST(i.created_at, (SELECT MIN(sm.created_at) FROM stock_movements sm WHERE sm.organization_id = :org AND sm.item_id = t.item_id)),
                          l.created_at) AS started_at
        ) starts
        WHERE t.uses > 0 OR t.ly_uses > 0
      )
      INSERT INTO usage_rates (organization_id, item_id, location_id, daily_rate, used, uses, history_days, last_used_at, last_year_used, last_year_uses, computed_at)
      SELECT :org, item_id, location_id,
             CASE WHEN span >= :min_history AND uses >= :min_uses
                  THEN GREATEST(weighted, 0) / (:half_life / LN(2) * (1 - EXP(-LN(2) * span / :half_life))) END,
             GREATEST(used, 0), uses, FLOOR(span)::integer, last_used_at,
             CASE WHEN year_of_history THEN GREATEST(ly_used, 0) END,
             CASE WHEN year_of_history THEN ly_uses END,
             :now
      FROM spans
      ON CONFLICT (organization_id, item_id, location_id) DO UPDATE SET
        daily_rate = EXCLUDED.daily_rate, used = EXCLUDED.used, uses = EXCLUDED.uses, history_days = EXCLUDED.history_days,
        last_used_at = EXCLUDED.last_used_at, last_year_used = EXCLUDED.last_year_used, last_year_uses = EXCLUDED.last_year_uses,
        computed_at = EXCLUDED.computed_at
    SQL

    # The items list's "Runs out" sort: soonest first (out of stock before anything), items without a rate last.
    RUNS_OUT_JOIN = "LEFT JOIN usage_rates runs_out ON runs_out.organization_id = items.organization_id AND runs_out.item_id = items.id " \
                    "AND runs_out.location_id IS NULL AND runs_out.daily_rate > 0".freeze
    RUNS_OUT_ORDER = "GREATEST(items.quantity_on_hand, 0) / runs_out.daily_rate ASC NULLS LAST".freeze

    def self.order_by_runs_out(items) = items.joins(RUNS_OUT_JOIN).order(Arel.sql(RUNS_OUT_ORDER), :name, :id)

    # Items that run out within `days` at their rate, those already out included.
    def self.runs_out_within(items, days)
      rates = UsageRate.whole_item.known.where("usage_rates.organization_id = items.organization_id AND usage_rates.item_id = items.id")
                       .where("items.quantity_on_hand <= usage_rates.daily_rate * ?", days.to_i)
      items.where(rates.arel.exists)
    end

    attr_reader :organization, :today

    def initialize(organization, now: Time.current)
      @organization = organization
      @now = now
      @today = now.in_time_zone(organization.zone).to_date
    end

    def lead_times = @lead_times ||= Purchasing::LeadTimes.new(organization)

    # { item_id => UsageRate } for the whole item.
    def rates(item_ids)
      return {} if item_ids.blank?
      UsageRate.where(organization_id: organization.id, item_id: item_ids).whole_item.index_by(&:item_id)
    end

    def outlook(item, rate: rates([ item.id ])[item.id]) = Outlook.new(item:, location: nil, rate:, on_hand: item.quantity_on_hand, today:)

    # Outlooks for a page of items, by id.
    def outlooks(items)
      found = rates(items.map(&:id))
      items.to_h { |item| [ item.id, outlook(item, rate: found[item.id]) ] }
    end

    # Each place's outlook, for an item's minimums (ReorderLevel with on_hand), by the level's id.
    def place_outlooks(item, levels)
      return {} if levels.empty?
      found = UsageRate.where(organization_id: organization.id, item_id: item.id, location_id: levels.map(&:location_id)).index_by(&:location_id)
      levels.to_h { |level| [ level.id, Outlook.new(item:, location: level.location, rate: found[level.location_id], on_hand: level.on_hand, today:) ] }
    end

    # What usage suggests for the item's own minimum: when it has none (and no place has one either) or its minimum is
    # far off. nil when it has no rate yet, or its minimum is about right.
    def suggestion(item, rate: rates([ item.id ])[item.id], place_minimums: item.reorder_levels.exists?)
      return unless rate&.known?
      return if item.min_quantity.nil? && place_minimums
      suggest(item, nil, rate, item.min_quantity, item.reorder_quantity)
    end

    # What usage at its place suggests for a place's own minimum, when that's far off.
    def place_suggestion(level, rate)
      return unless rate&.known?
      suggest(level.item, level.location, rate, level.min_quantity, level.reorder_quantity)
    end

    # The rule (ADR-078), also used by What to reorder: enough to cover the lead time and SAFETY_DAYS more.
    def self.minimum_for(item, daily_rate, lead_days) = round_up(daily_rate * (lead_days + SAFETY_DAYS), item)

    # REORDER_DAYS of use, in whole packs when the item is ordered by the pack.
    def self.reorder_for(item, daily_rate)
      quantity = round_up(daily_rate * REORDER_DAYS, item)
      pack = item.order_pack
      quantity = (quantity / pack.quantity).ceil * pack.quantity if pack
      [ quantity, item.quantity_step.to_d ].max
    end

    # Up to a whole number once it's 1 or more (22.79 L of oil reads as false precision: 23 L), else to the unit's places.
    def self.round_up(quantity, item)
      quantity = quantity.to_d
      [ quantity >= 1 ? quantity.ceil.to_d : quantity.ceil(item.decimal_places), item.quantity_step.to_d ].max
    end

    def self.stale?(current, suggested)
      return false if current.nil?
      (current - suggested).abs >= STALE_GAP && (current * STALE_RATIO < suggested || current > suggested * STALE_RATIO)
    end

    # Items that will run out before more could arrive, soonest first: the nearest open order's expected date if one
    # is on order (else an order placed today), after the vendor's lead time (typed, learned or assumed). Items already
    # out aren't included: that's Low and out of stock's job.
    def running_out_before_delivery
      @running_out_before_delivery ||= begin
        on_order = Purchasing::OnOrder.new(organization)
        candidates = UsageRate.where(organization_id: organization.id).whole_item.known.joins(:item)
                              .where(items: { archived_at: nil }).where("items.quantity_on_hand > 0")
                              .where("items.quantity_on_hand < usage_rates.daily_rate * ?", horizon(on_order))
                              .includes(item: %i[vendor unit]).to_a
        orders = on_order.entries(candidates.map(&:item_id))
        candidates.filter_map do |rate|
          item = rate.item
          runs_out = rate.runs_out_on(item.quantity_on_hand, today)
          order = orders[item.id]&.first
          lead = lead_times.lead_for(item.vendor)
          arrives = order&.expected_on || today + lead.days
          Shortfall.new(item:, rate:, runs_out_on: runs_out, arrives_on: arrives, order:, lead:) if runs_out < arrives
        end.sort_by { |s| [ s.runs_out_on, s.item.name.downcase, s.item.id ] }
      end
    end

    # What the rule gives for the item's own minimum, whether or not the one set is close (the API's suggested_minimum).
    def rule_for(item, rate)
      rate&.known? ? rule(item, nil, rate, item.min_quantity, item.reorder_quantity) : nil
    end

    private

    def rule(item, location, rate, current_minimum, current_reorder)
      lead = lead_times.lead_for(item.vendor)
      Suggestion.new(item:, location:, rate:, lead:, minimum: self.class.minimum_for(item, rate.daily_rate, lead.days),
                     reorder_quantity: self.class.reorder_for(item, rate.daily_rate), current_minimum:, current_reorder:)
    end

    def suggest(item, location, rate, current_minimum, current_reorder)
      found = rule(item, location, rate, current_minimum, current_reorder)
      found if current_minimum.nil? || self.class.stale?(current_minimum, found.minimum)
    end

    # The furthest ahead anything could arrive: the longest lead time any vendor has, or the latest open order.
    def horizon(on_order)
      leads = [ DEFAULT_LEAD_DAYS, organization.vendors.maximum(:lead_time_days).to_i, lead_times.all.values.map(&:days).max.to_i ]
      latest = on_order.lines.maximum("purchase_orders.expected_on")
      leads << (latest - today).to_i if latest
      leads.max + 1
    end
  end
end
