class PickListLine < ApplicationRecord
  include TenantScoped

  belongs_to :pick_list
  belongs_to :item
  belongs_to :location
  # Lot-tracked items are picked from one lot (ADR-030).
  belongs_to :lot, optional: true
  # Serialized items: the units picked, one row each.
  has_many :picked_units, -> { order(:id) }, class_name: "PickListLineUnit", dependent: :delete_all, inverse_of: :pick_list_line
  has_many :units, through: :picked_units, source: :item_unit

  validates :quantity_requested, numericality: { greater_than: 0 }
  validates :quantity_picked, numericality: { greater_than_or_equal_to: 0 }
  validates_same_organization :item, :location, :lot
  validate { errors.add(:quantity_picked, "can't be more than requested") if quantity_picked.to_d > quantity_requested.to_d }
  validate { errors.add(:lot, "belongs to another item") if lot && lot.item_id != item_id }
  validate { errors.add(:quantity_requested, "must be a whole number for serialized items") if item&.serialized? && quantity_requested.to_d != quantity_requested.to_d.round }

  before_validation { self.organization ||= pick_list&.organization }

  def short? = quantity_picked < quantity_requested
  def done? = quantity_picked >= quantity_requested
  def fraction_picked = quantity_requested.zero? ? 1 : [ quantity_picked / quantity_requested, 1 ].min
  def tracked? = item.serialized? || item.track_lots?
end
