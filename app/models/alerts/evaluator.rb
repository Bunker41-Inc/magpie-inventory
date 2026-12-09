module Alerts
  # Opens and resolves organization-level alerts. Each condition has a stable dedupe key. An alert stays open until its
  # condition clears, then resolves itself and says why (ADR-079). A dismissed alert stays dismissed while the same
  # condition lasts: it comes back only when it gets worse (low becomes out of stock, expiring becomes expired) or clears
  # and happens again. Nobody is told from here: Alerts::Summary sends one line per kind.
  module Evaluator
    module_function

    STOCK_KINDS = Alert::STOCK_KINDS
    LOT_KINDS = %w[expiring expired].freeze
    # A unit that isn't here (sold, used, thrown out or lost) doesn't need maintenance.
    UNIT_STATUSES = %w[in_stock checked_out].freeze
    CHECKOUT_REASONS = { "returned" => "returned", "lost" => "lost", "undone" => "undone" }.freeze

    # One alert that isn't part of a sweep (a count ready for review). `notified: true` when the caller tells people
    # itself. Returns the alert.
    def open!(organization, kind:, key:, title:, subject: nil, severity: "warning", body: nil, url_path: nil, data: {}, notified: false)
      Batch.new(organization, [ key ]).open(kind:, key:, title:, subject:, severity:, body:, url_path:, data:, notified:).first
    end

    def resolve!(organization, key, reason = "cleared") = resolve_keys!(organization, [ key ], reason)

    # Open and dismissed alerts for these keys clear, with the reason shown under Cleared today.
    def resolve_keys!(organization, keys, reason)
      return 0 if keys.empty?
      now = Time.current
      Alert.current.where(organization:, dedupe_key: keys).update_all(status: "resolved", resolution: reason, resolved_at: now, updated_at: now)
    end

    # Current alerts about one record (a check-out, a serial number, a count) clear when it changes.
    def resolve_about!(subject, kinds, reason)
      now = Time.current
      Alert.current.where(organization_id: subject.organization_id, subject:, kind: kinds)
           .update_all(status: "resolved", resolution: reason, resolved_at: now, updated_at: now)
    end

    # Called after every stock change, and when what's on order changes (StockAlertsJob). Nothing is raised or kept for
    # stock whose shortfall open purchase orders cover (ADR-074): on hand plus on order above the minimum.
    def check_stock(organization, item_ids)
      item_ids = Array(item_ids).compact.uniq
      return if item_ids.empty?
      item_ids.each_slice(1_000) do |ids|
        on_order = Purchasing::OnOrder.new(organization).totals(ids)
        batch = Batch.new(organization, ids.flat_map { |id| [ "low_stock:#{id}", "out_of_stock:#{id}" ] })
        organization.items.where(id: ids).each do |item|
          low_key, out_key = "low_stock:#{item.id}", "out_of_stock:#{item.id}"
          reason = if item.archived? then "archived"
          elsif item.min_quantity.nil? then "no_minimum"
          elsif item.low_stock? && item.quantity_on_hand + (on_order[item.id] || 0) > item.min_quantity then "on_order"
          elsif !item.low_stock? then "restocked"
          end
          if reason
            batch.resolve(low_key, reason)
            batch.resolve(out_key, reason)
          elsif item.out_of_stock?
            batch.resolve(low_key, "superseded") # worse: the out of stock alert comes back even if low was dismissed
            batch.open(kind: "out_of_stock", key: out_key, subject: item, severity: "critical", title: "#{item.name} is out of stock", url_path: "/items/#{item.id}")
          else
            unless batch.current(low_key)
              Webhooks.publish(organization, "item.low_stock", { item_id: item.id, name: item.name, quantity: Quantity.to_api(item.quantity_on_hand), min_quantity: Quantity.to_api(item.min_quantity) })
            end
            batch.resolve(out_key, "superseded")
            # Better than out of stock: dismissed while out, it stays dismissed now it's low.
            batch.open(kind: "low_stock", key: low_key, carry_from: out_key, subject: item, title: "#{item.name} is low",
                       body: "#{Quantity.format(item.quantity_on_hand, item)} left (minimum #{Quantity.format(item.min_quantity, item)})", url_path: "/items/#{item.id}")
          end
        end
        batch.flush!
      end
      check_reorder_levels(organization, item_ids)
      settle_lots(organization, item_ids)
    end

    # Location minimums (ADR-025): one alert per item and location.
    def check_reorder_levels(organization, item_ids)
      levels = organization.reorder_levels.where(item_id: item_ids).with_on_hand.includes(:item, :location).to_a
      return if levels.empty?
      # What's on order for each place (delivering there or inside it), as What to reorder counts it.
      on_order = Purchasing::OnOrder.new(organization).at_locations(levels.select(&:low?).map { |level| [ level.item_id, level.location_id ] })
      batch = Batch.new(organization, levels.flat_map { |level| ReorderLevel.alert_keys(level.item_id, level.location_id) })
      levels.each do |level|
        item, location = level.item, level.location
        low_key, out_key = ReorderLevel.alert_keys(item.id, location.id)
        attrs = { subject: item, url_path: "/items/#{item.id}", data: { "location_id" => location.id } }
        reason = if item.archived? || location.archived? then "archived"
        elsif level.low? && level.on_hand + on_order[[ item.id, location.id ]].to_d > level.min_quantity then "on_order"
        elsif !level.low? then "restocked"
        end
        if reason
          batch.resolve(low_key, reason)
          batch.resolve(out_key, reason)
        elsif level.out?
          batch.resolve(low_key, "superseded")
          batch.open(kind: "out_of_stock", key: out_key, severity: "critical", title: "#{item.name} is out at #{location.name}", **attrs)
        else
          unless batch.current(low_key)
            Webhooks.publish(organization, "item.low_stock", { item_id: item.id, name: item.name, quantity: Quantity.to_api(level.on_hand),
                                                               min_quantity: Quantity.to_api(level.min_quantity), location_id: location.id, location: location.path_name })
          end
          batch.resolve(out_key, "superseded")
          batch.open(kind: "low_stock", key: low_key, carry_from: out_key, title: "#{item.name} is low at #{location.name}",
                     body: "#{Quantity.format(level.on_hand, item)} left there (minimum #{Quantity.format(level.min_quantity, item)})", **attrs)
        end
      end
      batch.flush!
    end

    # After a stock change: a lot of these items that's used up or thrown out has nothing left to warn about.
    def settle_lots(organization, item_ids)
      alerts = Alert.current.where(organization:, kind: LOT_KINDS, subject_type: "Lot")
                    .where(subject_id: organization.lots.where(item_id: item_ids).select(:id)).pluck(:dedupe_key, :subject_id)
      return if alerts.empty?
      stocked = organization.stock_levels.nonzero.where(lot_id: alerts.map(&:last)).distinct.pluck(:lot_id).to_set
      resolve_keys!(organization, alerts.reject { |_, lot_id| stocked.include?(lot_id) }.map(&:first), "used_up")
    end

    # Daily sweep: dates that have come due, and everything still open (or dismissed) looked at again, so an alert whose
    # condition has gone clears even when nothing else noticed (a minimum removed, an order placed, a date changed).
    def daily(organization)
      stock = Alert.current.where(organization:, kind: STOCK_KINDS, subject_type: "Item").distinct.pluck(:subject_id)
      check_stock(organization, stock) if stock.any?
      check_lots(organization)
      check_checkouts(organization)
      check_maintenance(organization)
      check_counts(organization)
    end

    def check_lots(organization)
      today = Date.current
      warn_until = today + organization.expiry_warning_days
      levels = organization.stock_levels.nonzero.joins(:lot).merge(Lot.where(expires_on: ..warn_until)).includes(:item, :location, :lot)
      expiring = levels.group_by(&:lot)
      current = Alert.current.where(organization:, kind: LOT_KINDS).pluck(:dedupe_key, :subject_id)
      batch = Batch.new(organization, expiring.keys.flat_map { |lot| [ "lot:#{lot.id}:expired", "lot:#{lot.id}:expiring" ] } + current.map(&:first))
      wanted = Set.new
      expiring.each do |lot, lot_levels|
        expired = lot.expires_on < today
        key = "lot:#{lot.id}:#{expired ? 'expired' : 'expiring'}"
        wanted << key
        batch.resolve("lot:#{lot.id}:expiring", "superseded") if expired
        batch.open(kind: expired ? "expired" : "expiring", key:, subject: lot, severity: expired ? "critical" : "warning",
                   title: "#{lot.item.name} lot #{lot.number} #{expired ? 'has expired' : "expires #{lot.expires_on.to_fs(:long)}"}",
                   body: lot_levels.map { |l| "#{Quantity.format(l.quantity, l.item)} at #{l.location.name}" }.join(", "), url_path: "/items/#{lot.item_id}")
      end
      # No longer expiring with stock left: used up or thrown out, or its date was changed.
      stale = current.reject { |key, _| wanted.include?(key) }
      stocked = organization.stock_levels.nonzero.where(lot_id: stale.map(&:last)).distinct.pluck(:lot_id).to_set
      stale.each { |key, lot_id| batch.resolve(key, stocked.include?(lot_id) ? "rescheduled" : "used_up") }
      batch.flush!
    end

    def check_checkouts(organization)
      overdue = organization.checkouts.open.where(due_at: ...Time.current).includes(:item, :person).to_a
      current = Alert.current.where(organization:, kind: "checkout_overdue").pluck(:dedupe_key, :subject_id)
      keys = overdue.to_h { |checkout| [ checkout, "checkout:#{checkout.id}:overdue" ] }
      batch = Batch.new(organization, keys.values + current.map(&:first))
      overdue.each do |checkout|
        _, created = batch.open(kind: "checkout_overdue", key: keys[checkout], subject: checkout, title: "#{checkout.item.name} is overdue from #{checkout.holder_name}",
                                body: "Was due #{checkout.due_at.to_date.to_fs(:long)}", url_path: "/checkouts/#{checkout.id}")
        next unless created
        Webhooks.publish(organization, "checkout.overdue", { checkout_id: checkout.id, item_id: checkout.item_id, holder: checkout.holder_name, due_at: checkout.due_at&.iso8601 })
      end
      wanted = keys.values.to_set
      stale = current.reject { |key, _| wanted.include?(key) }
      statuses = organization.checkouts.where(id: stale.map(&:last)).pluck(:id, :status).to_h
      # Still out but not overdue: its due date moved.
      stale.each { |key, id| batch.resolve(key, statuses[id] ? CHECKOUT_REASONS.fetch(statuses[id], "rescheduled") : "cleared") }
      batch.flush!
    end

    def check_maintenance(organization)
      today = Date.current
      units = organization.item_units.where(maintenance_due_on: ..today, status: UNIT_STATUSES).includes(:item).to_a
      current = Alert.current.where(organization:, kind: "maintenance_due").pluck(:dedupe_key, :subject_id)
      keys = units.to_h { |unit| [ unit, maintenance_key(unit) ] }
      batch = Batch.new(organization, keys.values + current.map(&:first))
      units.each do |unit|
        batch.open(kind: "maintenance_due", key: keys[unit], subject: unit, title: "#{unit.item.name} #{unit.serial_number} needs maintenance",
                   url_path: "/items/#{unit.item_id}/serials")
      end
      wanted = keys.values.to_set
      stale = current.reject { |key, _| wanted.include?(key) }
      now = organization.item_units.where(id: stale.map(&:last)).pluck(:id, :status, :maintenance_due_on).to_h { |id, *rest| [ id, rest ] }
      stale.each { |key, id| batch.resolve(key, unit_reason(*now[id], today)) }
      batch.flush!
    end

    def maintenance_key(unit) = "unit:#{unit.id}:maintenance:#{unit.maintenance_due_on}"

    # Why a serial number's maintenance alert cleared: done (the next date is later, or there's none), it's not here any
    # more, or its date changed to another that's also due.
    def unit_reason(status, due, today = Date.current)
      if status.nil? then "cleared"
      elsif !UNIT_STATUSES.include?(status) then "not_in_stock"
      elsif due.nil? || due > today then "maintained"
      else "rescheduled"
      end
    end

    def check_counts(organization)
      today = Date.current
      overdue = organization.stock_counts.active.where(due_on: ...today).to_a
      current = Alert.current.where(organization:, kind: %w[count_overdue count_review]).pluck(:dedupe_key, :subject_id, :kind)
      keys = overdue.to_h { |count| [ count, "count:#{count.id}:overdue" ] }
      batch = Batch.new(organization, keys.values + current.map(&:first))
      overdue.each do |count|
        batch.open(kind: "count_overdue", key: keys[count], subject: count, title: "#{count.name} was due #{count.due_on.to_fs(:long)}", url_path: "/counts/#{count.id}")
      end
      wanted = keys.values.to_set
      statuses = organization.stock_counts.where(id: current.map { |row| row[1] }).pluck(:id, :status).to_h
      current.each do |key, id, kind|
        status = statuses[id]
        if kind == "count_review"
          batch.resolve(key, status == "completed" ? "reviewed" : "finished") unless status == "in_review"
        elsif !wanted.include?(key)
          batch.resolve(key, status.nil? || %w[completed voided].include?(status) ? "finished" : "rescheduled")
        end
      end
      batch.flush!
    end

    # The alerts for a set of keys, read once; what clears is written once per reason at the end.
    class Batch
      def initialize(organization, keys)
        @org = organization
        @current = keys.empty? ? {} : Alert.current.where(organization:, dedupe_key: keys.uniq).order(:id).index_by(&:dedupe_key)
        @resolve = Hash.new { |hash, reason| hash[reason] = [] }
        @resolving = Set.new
      end

      def current(key) = @current[key]

      # The first reason given for a key is the one kept.
      def resolve(key, reason)
        return unless @current.key?(key) && @resolving.add?(key)
        @resolve[reason] << key
      end

      # [alert, new and to be told about]. Nothing new while one is open or dismissed for the key. With carry_from, a
      # dismissal of that key carries over: the condition got better, so the new alert starts dismissed.
      def open(key:, carry_from: nil, notified: false, **attrs)
        return [ @current[key], false ] if @current[key]
        dismissal = carry_from && @current[carry_from]&.then { |alert| alert if alert.dismissed? }
        now = Time.current
        carried = dismissal ? { status: "dismissed", dismissed_by_id: dismissal.dismissed_by_id, dismissed_at: dismissal.dismissed_at } : {}
        alert = Alert.create!(organization: @org, dedupe_key: key, triggered_at: now, notified_at: (now if notified || dismissal), **attrs, **carried)
        @current[key] = alert
        [ alert, dismissal.nil? ]
      rescue ActiveRecord::RecordNotUnique
        [ (@current[key] = Alert.current.find_by!(organization: @org, dedupe_key: key)), false ]
      end

      def flush!
        @resolve.each { |reason, keys| Evaluator.resolve_keys!(@org, keys, reason) }
        @resolve.clear
        @resolving.clear
      end
    end
  end
end
