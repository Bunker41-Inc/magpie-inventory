# Lifecycle: draft → (pending_approval →) approved → ordered →
#            partially_received → received → closed;   cancelled from early states.
class PurchaseOrder < ApplicationRecord
  include TenantScoped

  STATUSES = {
    "draft" => "Draft", "pending_approval" => "Waiting for approval", "approved" => "Approved", "ordered" => "Ordered",
    "partially_received" => "Partly received", "received" => "Received", "closed" => "Closed", "cancelled" => "Cancelled"
  }.freeze

  belongs_to :vendor
  belongs_to :ship_to_location, class_name: "Location", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :submitted_by, class_name: "User", optional: true
  belongs_to :approved_by, class_name: "User", optional: true
  belongs_to :stock_count, optional: true # the count it was made from
  has_many :lines, -> { order(:position, :id) }, class_name: "PurchaseOrderLine", dependent: :destroy, inverse_of: :purchase_order
  has_many :receipts, dependent: :restrict_with_error

  accepts_nested_attributes_for :lines, allow_destroy: true, reject_if: ->(a) { a["item_id"].blank? }

  validates :status, inclusion: { in: STATUSES.keys }
  validates :tax, :shipping, :discount, numericality: { greater_than_or_equal_to: 0 }
  validates_same_organization :vendor, :ship_to_location, :stock_count
  validate :lines_editable_only_in_draft, on: :update

  before_validation on: :create do
    self.number ||= organization&.next_number("purchase_order")
    self.currency ||= organization&.currency
  end

  scope :open, -> { where(status: %w[draft pending_approval approved ordered partially_received]) }
  # Ordered, not all here, and past the day it was expected.
  scope :late, ->(today = Date.current) { where(status: %w[ordered partially_received]).where(expected_on: ...today) }
  scope :recent, -> { order(created_at: :desc) }
  # Waiting for approval, and this member could approve it: not one they submitted while self-approval is off (ADR-074).
  scope :awaiting_approval_by, ->(membership) {
    waiting = where(status: "pending_approval")
    membership.organization.allow_self_approval ? waiting : waiting.where("purchase_orders.submitted_by_id IS DISTINCT FROM ?", membership.user_id)
  }

  def reference = "PO-#{number.to_s.rjust(6, '0')}"
  def status_label = STATUSES[status]
  STATUSES.each_key { |s| define_method(:"#{s}?") { status == s } }

  def editable? = draft?
  # The same check Purchasing::Workflow.approve! makes, so Approve is only offered to someone it would work for.
  def approvable_by?(membership) = pending_approval? && membership.can?("purchasing.approve") && !own_submission?(membership)
  def own_submission?(membership) = submitted_by_id == membership.user_id && !organization.allow_self_approval
  def receivable? = ordered? || partially_received?
  def late?(today = Date.current) = receivable? && expected_on.present? && expected_on < today
  def cancellable? = (draft? || pending_approval? || approved? || ordered?) && receipts.none?

  # Closed with lines that never fully arrived (PurchaseOrderLine#quantity_short).
  def short_lines = lines.select { |l| l.quantity_short.positive? }
  def closed_short? = closed? && short_lines.any?

  # When it should arrive if it's placed on `day`: after the vendor's lead time (ADR-074), unless a later date was
  # already set (what the vendor said). A date worked out when it was drafted moves on to the day it's placed.
  def expected_when_placed(day)
    lead = vendor.expected_on(day)
    [ lead, expected_on ].compact.max
  end

  # Where an open order has got, in a few words: "due Dec 14", "was due Dec 4" once it's late, or how far it is from
  # being sent ("draft, not sent yet"). For what's on order (ADR-074).
  def progress(today = organization.zone.today)
    day = ->(date) { date.strftime(date.year == today.year ? "%b %-d" : "%b %-d, %Y") }
    case status
    when "draft" then "draft, not sent yet"
    when "pending_approval" then "waiting for approval"
    when "approved" then "approved, not sent yet"
    when "ordered", "partially_received"
      if expected_on then late?(today) ? "was due #{day.(expected_on)}" : "due #{day.(expected_on)}"
      elsif ordered_at then "ordered #{day.(ordered_at.in_time_zone(organization.zone).to_date)}"
      end
    end
  end

  def subtotal = lines.sum { |l| l.line_total }
  def total = subtotal + tax + shipping - discount

  def approval_required?
    org = organization
    return false unless org.po_approval_required
    threshold = org.po_approval_threshold
    threshold.nil? || total >= threshold
  end

  private

  def lines_editable_only_in_draft
    return if status_was == "draft"
    errors.add(:base, "Lines can only change while the order is a draft") if lines.any? { |l| l.changed? && !l.quantity_received_changed? && !l.new_record? } || lines.any?(&:new_record?)
  end
end
