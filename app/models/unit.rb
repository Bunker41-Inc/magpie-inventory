class Unit < ApplicationRecord
  include TenantScoped

  # What stock is measured in. Not "Box": a box is how an item comes packed,
  # which is a pack on the item (ItemPack). Teams that only ever track whole
  # boxes can still add a Box unit.
  DEFAULTS = [
    { name: "Each", abbreviation: "ea", decimal_places: 0 },
    { name: "Kilogram", abbreviation: "kg", decimal_places: 3 },
    { name: "Pound", abbreviation: "lb", decimal_places: 2 },
    { name: "Liter", abbreviation: "L", decimal_places: 2 },
    { name: "Meter", abbreviation: "m", decimal_places: 2 },
    { name: "Foot", abbreviation: "ft", decimal_places: 2 }
  ].freeze

  has_many :items, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :abbreviation, presence: true, length: { maximum: 10 }
  validates :decimal_places, inclusion: { in: 0..4 }

  scope :ordered, -> { order(:name) }

  def step = decimal_places.zero? ? 1 : BigDecimal(10)**-decimal_places
end
