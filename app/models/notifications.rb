module Notifications
  KINDS = {
    "low_stock" => "Low or out of stock",
    "expiring" => "Expiring stock",
    "checkout_due" => "Checkouts due and overdue",
    "maintenance_due" => "Maintenance due",
    "approval_needed" => "Approvals waiting for you",
    "approval_decided" => "Decisions on your requests",
    "count_assigned" => "Counts assigned to you",
    "count_discrepancy" => "Count discrepancies",
    "mention" => "Mentions and comments",
    "import_export" => "Imports and exports finished"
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
    "mention" => %w[in_app email push],
    "import_export" => %w[in_app]
  }.freeze
end
