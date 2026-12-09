# A stock change waiting for approval (organization setting
# `require_adjustment_approval`). Stock is untouched until an approver accepts
# it; approval posts one ledger transaction and links it here. See
# Inventory::AdjustmentApproval for the workflow.
class AdjustmentRequest < ApplicationRecord
  include TenantScoped

  STATUSES = { "pending" => "Waiting for approval", "approved" => "Approved", "rejected" => "Rejected", "cancelled" => "Cancelled" }.freeze
  SOURCES = { "web" => "App", "api" => "API", "offline" => "Offline device", "item_create" => "New item" }.freeze

  belongs_to :item
  belongs_to :location
  belongs_to :lot, optional: true
  belongs_to :requested_by, class_name: "User"
  belongs_to :decided_by, class_name: "User", optional: true
  belongs_to :stock_transaction, optional: true

  validates :status, inclusion: { in: STATUSES.keys }
  validates :change, inclusion: { in: Inventory::Adjustment::CHANGES }
  validates :source, inclusion: { in: SOURCES.keys }
  validates :reason, :idempotency_key, presence: true
  validates :quantity_change, numericality: { other_than: 0 }
  validates :note, :decision_note, length: { maximum: 2000 }
  validates :job_reference, length: { maximum: Inventory::Ledger::JOB_REFERENCE_LENGTH }
  validates_same_organization :item, :location, :lot, :stock_transaction

  before_validation(on: :create) { self.number ||= organization&.next_number("adjustment_request") }

  scope :pending, -> { where(status: "pending") }
  scope :decided, -> { where.not(status: "pending") }
  scope :recent, -> { order(created_at: :desc, id: :desc) }
  # Requests at locations this member can see (location-restricted members
  # only see their own locations' requests).
  scope :visible_to, ->(membership) { where(location_id: membership.visible_locations.select(:id)) }
  # Waiting for this member to decide: at places they can see, and not their own while self-approval is off, since
  # they can't approve those (ADR-074).
  scope :awaiting_approval_by, ->(membership) {
    waiting = pending.visible_to(membership)
    membership.organization.allow_self_approval ? waiting : waiting.where("adjustment_requests.requested_by_id IS DISTINCT FROM ?", membership.user_id)
  }

  STATUSES.each_key { |s| define_method(:"#{s}?") { status == s } }

  def reference = "ADJ-#{number.to_s.rjust(6, '0')}"
  def status_label = STATUSES[status]
  def source_label = SOURCES[source]
  def to_s = reference

  def increase? = quantity_change.positive?

  # What the change does, in words: "Add 5", "Remove 2", "Set to 8 (−2)".
  def summary
    amount = Quantity.format(quantity_change.abs, item)
    case change
    when "add" then "Add #{amount}"
    when "remove" then "Remove #{amount}"
    else "Set to #{Quantity.format(quantity, item)} (#{increase? ? '+' : '−'}#{amount})"
    end
  end

  def reason_label = StockMovement::REASON_LABELS.fetch(reason, reason.humanize)

  # Current quantity of this item/location/lot, for reviewers.
  def current_quantity
    StockLevel.where(organization_id:, item_id:, location_id:, lot_id:).sum(:quantity)
  end

  # Quantity after approval if nothing else changes first. Approval applies the
  # *difference*, so movements made while the request waited are preserved.
  def projected_quantity = current_quantity + quantity_change

  # Current quantities for a list of requests in one query: { request_id => quantity }.
  def self.current_quantities(requests)
    requests = requests.to_a
    return {} if requests.empty?
    sums = StockLevel.where(organization_id: requests.first.organization_id, item_id: requests.map(&:item_id).uniq,
                            location_id: requests.map(&:location_id).uniq)
                     .group(:item_id, :location_id, :lot_id).sum(:quantity)
    requests.to_h { |r| [ r.id, sums.fetch([ r.item_id, r.location_id, r.lot_id ], 0) ] }
  end

  def url_path = "/adjustment_requests/#{id}"
end
