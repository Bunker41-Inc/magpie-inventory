module Alerts
  # Tells people about new alerts in one line per kind, with how many and what to do (ADR-079): "14 items went low or
  # out of stock · Order these", not one notification, email and push per item. AlertSummaryJob runs it every ten
  # minutes. Each run claims the open alerts no summary has covered yet, so nobody is told twice, and an alert that
  # cleared, was dismissed or was covered by an order (ADR-074) before then isn't told at all. Who hears follows the
  # alert (roles, and the places a location's minimum is at); how follows each person's notification settings
  # (Alerts::Notifier). An organization can hold them overnight (quiet hours, off unless chosen, on its own clock):
  # they wait for the morning.
  module Summary
    module_function

    # Which notification setting each kind of alert follows. A count ready for review is told when it's submitted.
    NOTIFICATION_KINDS = {
      "low_stock" => "low_stock", "out_of_stock" => "low_stock", "expiring" => "expiring", "expired" => "expiring",
      "maintenance_due" => "maintenance_due", "checkout_overdue" => "checkout_due", "count_overdue" => "count_assigned"
    }.freeze

    # Within the organization's quiet hours, when it holds alerts overnight: from (inclusive) until (exclusive), across
    # midnight when from is later. The same hour twice is never quiet.
    def quiet?(organization, now = Time.current)
      return false unless organization.alert_quiet_hours
      from, til = organization.alert_quiet_from, organization.alert_quiet_until
      return false if from == til
      hour = now.in_time_zone(organization.zone).hour
      from < til ? hour >= from && hour < til : hour >= from || hour < til
    end

    # Returns the notifications made. `force` ignores the quiet hours.
    def deliver(organization, now: Time.current, force: false)
      return [] if !force && quiet?(organization, now)
      alerts = claim(organization, now)
      return [] if alerts.empty?
      recipients = Recipients.new(organization)
      by_person = Hash.new { |hash, key| hash[key] = [] }
      alerts.each do |alert|
        kind = NOTIFICATION_KINDS[alert.kind] or next
        recipients.for(alert).each { |membership| by_person[[ kind, membership ]] << alert }
      end
      # The same kind, alerts and words for several people: one delivery to all of them.
      messages = by_person.group_by { |(kind, membership), list| message(organization, kind, list, membership) }
      messages.flat_map do |message, entries|
        Notifier.deliver(organization:, users: entries.map { |(_, membership), _| membership.user }, **message)
      end
    end

    # The open alerts not told yet, marked as told in the same transaction (two runs never share one).
    def claim(organization, now)
      Alert.transaction do
        alerts = Alert.open.where(organization:, notified_at: nil).order(:triggered_at, :id).lock("FOR UPDATE SKIP LOCKED").to_a
        Alert.where(id: alerts.map(&:id)).update_all(notified_at: now) if alerts.any?
        ActiveRecord::Associations::Preloader.new(records: alerts, associations: :subject).call
        alerts
      end
    end

    # What one person is told about some alerts of one kind: { kind:, title:, body:, url_path:, alerts_count: }. One
    # alert keeps its own words and link; more say how many things, and lead to where they can be dealt with together.
    def message(organization, kind, alerts, membership)
      things = alerts.map { |alert| [ alert.subject_type, alert.subject_id ] }.uniq.size
      single = alerts.one? ? alerts.first : nil
      title, body, path = case kind
      when "low_stock"
        order = organization.feature?("purchasing") && membership.can?("purchasing.manage")
        shop = !organization.feature?("purchasing") && membership.can?("stock.adjust") # the shopping list (ADR-080)
        out = alerts.count { |alert| alert.kind == "out_of_stock" }
        if single then [ single.title, [ single.body, ("Order it" if order) ].compact.join(" · "), single.url_path ]
        else
          [ "#{things} #{things == 1 ? 'item' : 'items'} went low or out of stock",
            [ ("#{out} out of stock" if out.positive?), (order ? "Order these" : shop ? "Shopping list" : "See what's low") ].compact.join(" · "),
            order ? "/purchase_orders/reorder" : shop ? "/shopping-list" : "/notifications?tab=attention" ]
        end
      when "expiring"
        expired = alerts.count { |alert| alert.kind == "expired" }
        if single then [ single.title, single.body, single.url_path ]
        else
          [ "#{things} lots are expiring or have expired", [ ("#{expired} expired" if expired.positive?), "Use these first" ].compact.join(" · "),
            "/notifications?tab=attention" ]
        end
      when "maintenance_due"
        single ? [ single.title, "Book it in", single.url_path ] : [ "#{things} items are due for maintenance", "See which", "/notifications?tab=attention" ]
      when "checkout_due"
        if single then [ single.title, single.body, single.url_path ]
        else
          [ "#{things} check-outs are overdue", "See who has them",
            membership.can?("checkouts.manage") ? "/checkouts?tab=overdue" : "/notifications?tab=attention" ]
        end
      when "count_assigned"
        single ? [ single.title, "Finish counting", single.url_path ] : [ "#{things} counts are past their due date", "Finish them", "/counts" ]
      end
      { kind:, title:, body: body.presence, url_path: path, alerts_count: things }
    end

    # Who hears about an alert, as before summaries: people who manage stock or orders (at the alert's place, for a
    # location's minimum), whoever has an overdue check-out and who checked it out, and a count's counters.
    class Recipients
      def initialize(organization)
        @org = organization
        @memberships = organization.memberships.active.includes(:role, :user, :membership_locations).order(:id).to_a
        @with = {}
        @locations = {}
      end

      def for(alert)
        case alert.kind
        when "checkout_overdue"
          checkout = alert.subject
          people = [ checkout&.checked_out_by_id, checkout&.person&.user_id ].compact
          (@memberships.select { |m| people.include?(m.user_id) } + with("checkouts.manage").first(10)).uniq
        when "count_overdue"
          counters = alert.subject ? alert.subject.assignments.pluck(:user_id) : []
          counters.any? ? @memberships.select { |m| counters.include?(m.user_id) } : with("counts.manage", "counts.perform").first(25)
        else
          with("purchasing.manage", "items.manage", location: location(alert.data["location_id"])).first(25)
        end
      end

      private

      def with(*permissions, location: nil)
        @with[[ permissions, location&.id ]] ||= @memberships.select { |m| permissions.any? { |p| m.can?(p, location:) } }
      end

      def location(id)
        return nil unless id
        @locations.fetch(id) { @locations[id] = @org.locations.find_by(id:) }
      end
    end
  end
end
