module Alerts
  # Turns events into per-person notifications, honoring each member's
  # channel preferences (in-app, email, push) and email frequency
  # (immediate, or a daily, weekly or monthly digest). Alert-linked notifications are created at
  # most once per person per alert.
  module Notifier
    module_function

    # Once someone has dealt with what a notification asked (an order or a stock change approved, sent back or
    # cancelled), everyone else's copy is marked read, so the bell only counts what still needs someone (ADR-060).
    def settle!(organization:, kind:, url_path:)
      Notification.where(organization:, kind:, url_path:, read_at: nil).update_all(read_at: Time.current)
    end

    def deliver(organization:, users:, kind:, title:, body: nil, url_path: nil, alert: nil)
      memberships = organization.memberships.active.where(user: Array(users).compact.uniq).includes(:user)
      memberships.filter_map do |membership|
        email = membership.notification_channel?(kind, "email")
        # Push sends a notification record, so push alone still needs one (and a tap on it opens it).
        push = membership.notification_channel?(kind, "push") && Push.configured?
        next unless membership.notification_channel?(kind, "in_app") || email || push
        notification = Notification.create!(organization:, user: membership.user, alert:, kind:, title:, body:, url_path:, created_at: Time.current)
        if email && email_frequency(membership) == "immediate"
          NotificationMailer.with(notification:).single.deliver_later
          notification.update_column(:emailed_at, Time.current)
        end
        Push.deliver(notification) if push
        notification
      rescue ActiveRecord::RecordNotUnique
        nil # already notified about this alert
      end
    end

    def email_frequency(membership) = membership.notification_preferences.fetch("email_frequency", "immediate")

    # With `location:`, only members who may act there (location-restricted
    # members outside it are left out).
    def members_with(organization, *permissions, location: nil)
      organization.memberships.active.includes(:role, :user, :membership_locations).select { |m| permissions.any? { |p| m.can?(p, location:) } }.map(&:user)
    end

    # ---- domain events ----------------------------------------------------------

    def purchase_approval_needed(po)
      approvers = members_with(po.organization, "purchasing.approve").reject { |u| u.id == po.submitted_by_id && !po.organization.allow_self_approval }
      deliver(organization: po.organization, users: approvers, kind: "approval_needed",
              title: "#{po.reference} needs approval", body: "#{po.vendor.name} · #{po.lines.size} lines",
              url_path: "/purchase_orders/#{po.id}")
    end

    # Not to the person who started it: they know.
    def count_assigned(count, actor: nil)
      users = count.assignees.to_a.presence || members_with(count.organization, "counts.perform")
      users = users.reject { |u| u == actor&.user }
      deliver(organization: count.organization, users:, kind: "count_assigned", title: "Count started: #{count.name}",
              body: [ count.scope_description, (count.due_on && "Due #{count.due_on.to_fs(:long)}") ].compact.join(" · "),
              url_path: "/counts/#{count.id}")
    end

    def count_submitted(count, actor: nil)
      alert = Evaluator.open!(count.organization, kind: "count_review", key: "count_review:#{count.id}", subject: count, severity: "info",
                              title: "#{count.name} is ready for review", url_path: "/counts/#{count.id}/review")
      approvers = members_with(count.organization, "counts.approve").reject { |u| u == actor&.user }
      deliver(organization: count.organization, users: approvers, kind: "count_discrepancy",
              title: alert.title, url_path: alert.url_path, alert:)
    end

    def mention(comment, users)
      deliver(organization: comment.organization, users:, kind: "mention", title: "#{comment.user.name} mentioned you",
              body: comment.body.truncate(140), url_path: comment.url_path)
    end
  end
end
