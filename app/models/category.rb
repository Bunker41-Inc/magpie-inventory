# Categories organize the item list, and can sit inside each other (like
# folders on a computer). They are not physical places — stock lives at
# Locations.
class Category < ApplicationRecord
  include TenantScoped
  include Archivable
  include Tree

  has_many :items, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 100 },
                   uniqueness: { scope: [ :organization_id, :parent_id ], case_sensitive: false }

  scope :ordered, -> { order(:position, :name) }

  def items_in_subtree = organization.items.where(category_id: subtree.select(:id))
end
