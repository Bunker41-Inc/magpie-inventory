# Stock set aside for a job or pick list. Lowers what's available to promise,
# never what's on hand (the ledger is untouched until stock actually moves).
class Reservation < ApplicationRecord
  include TenantScoped

  belongs_to :item
  belongs_to :location
  belongs_to :job, optional: true
  belongs_to :pick_list, optional: true
  belongs_to :created_by, class_name: "User", optional: true

  validates :quantity, numericality: { greater_than: 0 }
  validates_same_organization :item, :location, :job

  scope :active, -> { where(status: "active") }

  def self.reserved_quantity(item, location = nil)
    scope = active.where(organization_id: item.organization_id, item:)
    scope = scope.where(location:) if location
    scope.sum(:quantity)
  end
end
