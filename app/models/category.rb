class Category < ApplicationRecord
  include TenantScoped

  has_many :items, dependent: :nullify

  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :organization_id, case_sensitive: false }

  scope :ordered, -> { order(:name) }
end
