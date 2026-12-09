module Alerts
  # Opens and resolves organization-level alerts. Each condition has a stable
  # dedupe key; an alert stays open (and notifies once) until the condition
  # clears, then resolves itself.
  module Evaluator
    module_function

    def open!(organization, kind:, key:, title:, subject: nil, severity: "warning", body: nil, url_path: nil, data: {})
      Alert.open.find_by(organization:, dedupe_key: key) ||
        Alert.create!(organization:, kind:, dedupe_key: key, subject:, severity:, title:, body:, url_path:, data:, triggered_at: Time.current)
    rescue ActiveRecord::RecordNotUnique
      Alert.open.find_by!(organization:, dedupe_key: key)
    end

    def resolve!(organization, key)
      Alert.open.where(organization:, dedupe_key: key).update_all(status: "resolved", resolved_at: Time.current, updated_at: Time.current)
    end

    STOCK_KINDS = %w[low_stock out_of_stock].freeze

    # Called after every stock change, and when what's on order changes (StockAlertsJob). Nothing is raised or kept for
    # stock whose shortfall open purchase orders cover (ADR-074): on hand plus on order above the minimum.
    def check_stock(organization, item_ids)
      on_order = Purchasing::OnOrder.new(organization).totals(item_ids)
      organization.items.where(id: item_ids).find_each do |item|
        low_key, out_key = "low_stock:#{item.id}", "out_of_stock:#{item.id}"
        covered = item.low_stock? && item.quantity_on_hand + (on_order[item.id] || 0) > item.min_quantity
        if item.archived? || item.min_quantity.nil? || covered
          resolve!(organization, low_key)
          resolve!(organization, out_key)
        elsif item.out_of_stock?
          resolve!(organization, low_key)
          notify_new(organization, "low_stock", open_with_flag(organization, kind: "out_of_stock", key: out_key, subject: item, severity: "critical",
                                                               title: "#{item.name} is out of stock", url_path: "/items/#{item.id}"))
        elsif item.low_stock?
          resolve!(organization, out_key)
          Webhooks.publish(organization, "item.low_stock", { item_id: item.id, name: item.name, quantity: Quantity.to_api(item.quantity_on_hand), min_quantity: Quantity.to_api(item.min_quantity) }) unless Alert.open.exists?(organization:, dedupe_key: low_key)
          notify_new(organization, "low_stock", open_with_flag(organization, kind: "low_stock", key: low_key, subject: item,
                                                               title: "#{item.name} is low", body: "#{Quantity.format(item.quantity_on_hand, item)} left (minimum #{Quantity.format(item.min_quantity, item)})",
                                                               url_path: "/items/#{item.id}"))
        else
          resolve!(organization, low_key)
          resolve!(organization, out_key)
        end
      end
      check_reorder_levels(organization, item_ids)
    end

    # Location minimums (ADR-025): one alert per item and location, sent to
    # people who manage stock and can see that location.
    def check_reorder_levels(organization, item_ids)
      recipients = Hash.new { |h, location| h[location] = Notifier.members_with(organization, "purchasing.manage", "items.manage", location:).first(25) }
      levels = organization.reorder_levels.where(item_id: item_ids).with_on_hand.includes(:item, :location).to_a
      # What's on order for each place (delivering there or inside it), as What to reorder counts it.
      on_order = Purchasing::OnOrder.new(organization).at_locations(levels.select(&:low?).map { |level| [ level.item_id, level.location_id ] })
      levels.each do |level|
        item, location = level.item, level.location
        low_key, out_key = ReorderLevel.alert_keys(item.id, location.id)
        attrs = { subject: item, url_path: "/items/#{item.id}", data: { "location_id" => location.id } }
        users = -> { recipients[location] } # only looked up when an alert is new
        covered = level.low? && level.on_hand + on_order[[ item.id, location.id ]].to_d > level.min_quantity
        if item.archived? || location.archived? || covered
          resolve!(organization, low_key)
          resolve!(organization, out_key)
        elsif level.out?
          resolve!(organization, low_key)
          notify_new(organization, "low_stock", open_with_flag(organization, kind: "out_of_stock", key: out_key, severity: "critical",
                                                               title: "#{item.name} is out at #{location.name}", **attrs), users:)
        elsif level.low?
          resolve!(organization, out_key)
          unless Alert.open.exists?(organization:, dedupe_key: low_key)
            Webhooks.publish(organization, "item.low_stock", { item_id: item.id, name: item.name, quantity: Quantity.to_api(level.on_hand),
                                                               min_quantity: Quantity.to_api(level.min_quantity), location_id: location.id, location: location.path_name })
          end
          notify_new(organization, "low_stock", open_with_flag(organization, kind: "low_stock", key: low_key, title: "#{item.name} is low at #{location.name}",
                                                               body: "#{Quantity.format(level.on_hand, item)} left there (minimum #{Quantity.format(level.min_quantity, item)})", **attrs), users:)
        else
          resolve!(organization, low_key)
          resolve!(organization, out_key)
        end
      end
    end

    # Daily sweep: dates that have come due, and low and out-of-stock alerts looked at again (a minimum removed, or an
    # order placed without a stock change, settles them).
    def daily(organization)
      stock_alerts = Alert.open.where(organization:, kind: STOCK_KINDS, subject_type: "Item").distinct.pluck(:subject_id)
      check_stock(organization, stock_alerts) if stock_alerts.any?
      today = Date.current
      warn_until = today + organization.expiry_warning_days

      levels = organization.stock_levels.nonzero.joins(:lot).merge(Lot.where(expires_on: ..warn_until)).includes(:item, :location, :lot)
      expiring = levels.group_by(&:lot)
      expiring.each do |lot, lot_levels|
        expired = lot.expires_on < today
        notify_new(organization, "expiring", open_with_flag(organization, kind: expired ? "expired" : "expiring", key: "lot:#{lot.id}:#{expired ? 'expired' : 'expiring'}",
                                                            subject: lot, severity: expired ? "critical" : "warning",
                                                            title: "#{lot.item.name} lot #{lot.number} #{expired ? 'has expired' : "expires #{lot.expires_on.to_fs(:long)}"}",
                                                            body: lot_levels.map { |l| "#{Quantity.format(l.quantity, l.item)} at #{l.location.name}" }.join(", "),
                                                            url_path: "/items/#{lot.item_id}"))
      end

      organization.checkouts.open.where(due_at: ...Time.current).includes(:item, :person, :checked_out_by).find_each do |checkout|
        alert, created = open_with_flag(organization, kind: "checkout_overdue", key: "checkout:#{checkout.id}:overdue", subject: checkout,
                                        title: "#{checkout.item.name} is overdue from #{checkout.holder_name}",
                                        body: "Was due #{checkout.due_at.to_date.to_fs(:long)}", url_path: "/checkouts/#{checkout.id}")
        next unless created
        Webhooks.publish(organization, "checkout.overdue", { checkout_id: checkout.id, item_id: checkout.item_id, holder: checkout.holder_name, due_at: checkout.due_at&.iso8601 })
        users = [ checkout.checked_out_by, checkout.person&.user, *Notifier.members_with(organization, "checkouts.manage").first(10) ].compact
        Notifier.deliver(organization:, users:, kind: "checkout_due", title: alert.title, body: alert.body, url_path: alert.url_path, alert:)
      end
      organization.checkouts.where(status: "returned").pluck(:id).each { |id| resolve!(organization, "checkout:#{id}:overdue") }

      organization.item_units.where(maintenance_due_on: ..today).includes(:item).find_each do |unit|
        notify_new(organization, "maintenance_due", open_with_flag(organization, kind: "maintenance_due", key: "unit:#{unit.id}:maintenance:#{unit.maintenance_due_on}",
                                                                   subject: unit, title: "#{unit.item.name} #{unit.serial_number} needs maintenance",
                                                                   url_path: "/items/#{unit.item_id}/serials"))
      end

      organization.stock_counts.active.where(due_on: ...today).find_each do |count|
        notify_new(organization, "count_assigned", open_with_flag(organization, kind: "count_overdue", key: "count:#{count.id}:overdue", subject: count,
                                                                  title: "#{count.name} was due #{count.due_on.to_fs(:long)}", url_path: "/counts/#{count.id}"),
                   users: count.assignees.to_a.presence)
      end
      organization.stock_counts.finished.pluck(:id).each do |id|
        resolve!(organization, "count:#{id}:overdue")
        resolve!(organization, "count_review:#{id}")
      end
    end

    def open_with_flag(organization, key:, **attrs)
      existing = Alert.open.find_by(organization:, dedupe_key: key)
      return [ existing, false ] if existing
      alert = Alert.create!(organization:, dedupe_key: key, triggered_at: Time.current, **attrs)
      [ alert, true ]
    rescue ActiveRecord::RecordNotUnique
      [ Alert.open.find_by!(organization:, dedupe_key: key), false ]
    end

    def notify_new(organization, kind, pair, users: nil)
      alert, created = pair
      return alert unless created
      users = users.call if users.respond_to?(:call)
      users ||= Notifier.members_with(organization, "purchasing.manage", "items.manage").first(25)
      Notifier.deliver(organization:, users:, kind:, title: alert.title, body: alert.body, url_path: alert.url_path, alert:)
      alert
    end
  end
end
