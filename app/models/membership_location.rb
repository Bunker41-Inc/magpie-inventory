class MembershipLocation < ApplicationRecord
  include TenantScoped

  belongs_to :membership
  belongs_to :location

  validates_same_organization :membership, :location
  validates :location_id, uniqueness: { scope: :membership_id }
end
