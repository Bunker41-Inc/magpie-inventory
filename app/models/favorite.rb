class Favorite < ApplicationRecord
  include TenantScoped

  belongs_to :user
  belongs_to :item

  validates :item_id, uniqueness: { scope: [ :organization_id, :user_id ] }
  validates_same_organization :item
end
