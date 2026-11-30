class Lot < ApplicationRecord
  include TenantScoped

  belongs_to :item
  has_many :stock_levels, dependent: :restrict_with_error

  normalizes :number, with: ->(n) { n.to_s.strip }

  validates :number, presence: true, length: { maximum: 60 }, uniqueness: { scope: [ :organization_id, :item_id ], case_sensitive: false }
  validates_same_organization :item
  validate { errors.add(:item, "doesn't track lots") if item && !item.track_lots? }

  scope :expiring_within, ->(days) { where(expires_on: ..days.days.from_now.to_date) }
  scope :ordered_fefo, -> { order(Arel.sql("expires_on ASC NULLS LAST"), :number) }

  def expired? = expires_on.present? && expires_on < Date.current
  def label = expires_on ? "#{number} (exp. #{expires_on.to_fs(:long)})" : number
end
