class Alert < ApplicationRecord
  include TenantScoped

  KINDS = {
    "low_stock" => "Low stock", "out_of_stock" => "Out of stock", "expiring" => "Expiring soon", "expired" => "Expired",
    "checkout_overdue" => "Overdue", "maintenance_due" => "Maintenance due", "count_overdue" => "Count overdue",
    "count_review" => "Count ready for review", "approval_needed" => "Approval needed"
  }.freeze

  STOCK_KINDS = %w[low_stock out_of_stock].freeze
  # Open, or dismissed while its condition lasts (ADR-079): either way it isn't raised again.
  CURRENT = %w[open dismissed].freeze

  # Why an alert cleared, said under Cleared today (ADR-079). "superseded" is a low alert that became out of stock (or
  # back), or an expiring lot that expired: another alert carries on, so it isn't counted as cleared.
  RESOLUTIONS = {
    "restocked" => "Back above the minimum", "on_order" => "Covered by an order", "no_minimum" => "Minimum removed",
    "archived" => "Archived", "used_up" => "Lot used up or thrown out", "maintained" => "Maintenance done",
    "not_in_stock" => "No longer in stock", "returned" => "Returned", "lost" => "Recorded as lost", "undone" => "Check-out undone",
    "rescheduled" => "Date changed", "finished" => "Count finished", "reviewed" => "Count reviewed",
    "superseded" => "Replaced by a newer alert", "cleared" => "No longer applies"
  }.freeze

  belongs_to :subject, polymorphic: true, optional: true
  belongs_to :dismissed_by, class_name: "User", optional: true
  has_many :notifications, dependent: :nullify

  scope :open, -> { where(status: "open") }
  scope :current, -> { where(status: CURRENT) }
  scope :recent, -> { order(triggered_at: :desc) }
  # Cleared since `time`, not counting alerts another one carries on from.
  scope :cleared_since, ->(time) { where(status: "resolved", resolved_at: time..).where("alerts.resolution IS DISTINCT FROM 'superseded'") }
  # What this member may see: a location's minimum (ADR-025) or an alert about a location only where they work.
  scope :visible_to, lambda { |membership|
    next all unless membership.restricted_to_locations?
    ids = membership.visible_locations.pluck(:id).presence || [ 0 ]
    where("alerts.data->>'location_id' IS NULL OR (alerts.data->>'location_id')::bigint IN (?)", ids)
      .where("alerts.subject_type IS DISTINCT FROM 'Location' OR alerts.subject_id IN (?)", ids)
  }

  def kind_label = KINDS.fetch(kind, kind.humanize)
  def resolution_label = RESOLUTIONS.fetch(resolution.to_s, RESOLUTIONS["cleared"])
  def open? = status == "open"
  def dismissed? = status == "dismissed"
end
