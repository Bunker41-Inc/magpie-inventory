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

  def reference = "PO-#{number.to_s.rjust(6, '0')}"
  def status_label = STATUSES[status]
  STATUSES.each_key { |s| define_method(:"#{s}?") { status == s } }

  def editable? = draft?
  def receivable? = ordered? || partially_received?
  def late?(today = Date.current) = receivable? && expected_on.present? && expected_on < today
  def cancellable? = (draft? || pending_approval? || approved? || ordered?) && receipts.none?

  # Closed with lines that never fully arrived (PurchaseOrderLine#quantity_short).
  def short_lines = lines.select { |l| l.quantity_short.positive? }
  def closed_short? = closed? && short_lines.any?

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
