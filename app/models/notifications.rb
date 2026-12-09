module Notifications
  KINDS = {
    "low_stock" => "Low or out of stock",
    "expiring" => "Expiring stock",
    "checkout_due" => "Check-outs overdue",
    "maintenance_due" => "Maintenance due",
    "approval_needed" => "Approvals waiting for you",
    "approval_decided" => "Decisions on your requests",
    "count_assigned" => "Counts for you",
    "count_discrepancy" => "Counts ready for review",
    "import_export" => "Imports and exports finished"
  }.freeze

  # Under each kind on Notification settings: what it sends, in a few words (ADR-079).
  HINTS = {
    "low_stock" => "One line for everything that went low, with Order these. Nothing for stock already on order.",
    "expiring" => "Lots expiring soon or expired, in one line.",
    "checkout_due" => "Tools and equipment past their due date.",
    "maintenance_due" => "Serial numbers due for maintenance.",
    "approval_needed" => "Stock changes and purchase orders waiting for you to decide.",
    "approval_decided" => "When someone approves or rejects what you asked for.",
    "count_assigned" => "Counts given to you, and counts past their due date.",
    "count_discrepancy" => "Counts that are finished and ready to review.",
    "import_export" => "When a file you imported or exported is ready."
  }.freeze

  CHANNELS = %w[in_app email push].freeze

  DEFAULT_CHANNELS = {
    "low_stock" => %w[in_app email],
    "expiring" => %w[in_app email],
    "checkout_due" => %w[in_app email push],
    "maintenance_due" => %w[in_app email],
    "approval_needed" => %w[in_app email push],
    "approval_decided" => %w[in_app email push],
    "count_assigned" => %w[in_app email push],
    "count_discrepancy" => %w[in_app],
    "import_export" => %w[in_app]
  }.freeze

  # An email summary says one line per kind, with how many and what to do (ADR-079). %{count} is the number of things
  # (summaries of alerts say how many they cover; anything else counts once).
  DIGEST = {
    "low_stock" => [ "%{count} items went low or out of stock", "See what's low", "/notifications?tab=attention" ],
    "expiring" => [ "%{count} lots are expiring or have expired", "Use these first", "/notifications?tab=attention" ],
    "checkout_due" => [ "%{count} check-outs are overdue", "See who has them", "/notifications?tab=attention" ],
    "maintenance_due" => [ "%{count} items are due for maintenance", "See which", "/notifications?tab=attention" ],
    "approval_needed" => [ "%{count} requests are waiting for your approval", "Review them", "/notifications" ],
    "approval_decided" => [ "%{count} of your requests were decided", "See the decisions", "/notifications" ],
    "count_assigned" => [ "%{count} counts for you", "Start counting", "/counts" ],
    "count_discrepancy" => [ "%{count} counts are ready for review", "Review them", "/counts" ],
    "import_export" => [ "%{count} imports and exports finished", "See them", "/notifications" ]
  }.freeze
  ORDER_PATH = "/purchase_orders/reorder".freeze

  Line = Data.define(:text, :detail, :action, :path)

  # The digest's lines, one per kind, in the order they first happened. A kind with one notification keeps its own words
  # and link; several say how many and lead to where they're dealt with together.
  def self.digest_lines(notifications)
    notifications.group_by(&:kind).map do |kind, list|
      latest = list.max_by(&:created_at)
      if list.one?
        Line.new(text: latest.title, detail: latest.body, action: "Open", path: latest.url_path)
      else
        count = list.sum { |n| n.alerts_count || 1 }
        text, action, path = DIGEST.fetch(kind, [ "%{count} notifications", "See them", "/notifications" ])
        # Low stock leads to ordering for people who can order (the summaries said Order these).
        action, path = "Order these", ORDER_PATH if kind == "low_stock" && list.any? { |n| n.url_path == ORDER_PATH }
        Line.new(text: format(text, count: ActiveSupport::NumberHelper.number_to_delimited(count)), detail: nil, action:, path:)
      end
    end
  end
end
