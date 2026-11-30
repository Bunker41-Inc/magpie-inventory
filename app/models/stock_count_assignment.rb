class StockCountAssignment < ApplicationRecord
  include TenantScoped

  belongs_to :stock_count
  belongs_to :user
  belongs_to :location, optional: true

  validates_same_organization :stock_count, :location
  validate { errors.add(:user, "isn't a member") if user && organization && !user.member_of?(organization) }
end
