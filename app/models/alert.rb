class Alert < ApplicationRecord
  include TenantScoped

  KINDS = {
    "low_stock" => "Low stock", "out_of_stock" => "Out of stock", "expiring" => "Expiring soon", "expired" => "Expired",
    "checkout_overdue" => "Overdue", "maintenance_due" => "Maintenance due", "count_overdue" => "Count overdue",
    "count_review" => "Count ready for review", "approval_needed" => "Approval needed"
  }.freeze

  belongs_to :subject, polymorphic: true, optional: true
  belongs_to :dismissed_by, class_name: "User", optional: true
  has_many :notifications, dependent: :nullify

  scope :open, -> { where(status: "open") }
  scope :recent, -> { order(triggered_at: :desc) }

  def kind_label = KINDS.fetch(kind, kind.humanize)
  def open? = status == "open"
end
