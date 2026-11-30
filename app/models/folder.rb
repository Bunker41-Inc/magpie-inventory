# Folders organize the item list (like folders on a computer). They are not
# physical places — stock lives at Locations.
class Folder < ApplicationRecord
  include TenantScoped
  include Archivable
  include Tree

  has_many :items, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 100 },
                   uniqueness: { scope: [ :organization_id, :parent_id ], case_sensitive: false }

  scope :ordered, -> { order(:position, :name) }

  def items_in_subtree = organization.items.where(folder_id: subtree.select(:id))
end
