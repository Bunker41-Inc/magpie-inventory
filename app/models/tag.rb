class Tag < ApplicationRecord
  include TenantScoped

  has_many :item_tags, dependent: :delete_all
  has_many :items, through: :item_tags

  normalizes :name, with: ->(n) { n.to_s.strip.squeeze(" ") }

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :organization_id, case_sensitive: false }

  scope :ordered, -> { order(:name) }
end
