class ItemTag < ApplicationRecord
  include TenantScoped

  belongs_to :item
  belongs_to :tag

  validates_same_organization :item, :tag
end
