# How an item comes packed, e.g. a "Case" of 12 (ADR-026). Counting "3 cases"
# records 36; a barcode printed on the case counts 12 per scan; the pack used
# for ordering is the default on purchase order lines. Stock is always kept
# in the item's own unit.
class ItemPack < ApplicationRecord
  include TenantScoped

  belongs_to :item, touch: true # so offline devices and the API changes feed hear of it (ADR-048)
  has_many :item_barcodes, dependent: :nullify

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :item_id, case_sensitive: false }
  validates :quantity, numericality: { greater_than: 0, other_than: 1, message: "must be more than 0 and not 1 (a pack of 1 is the item itself)" }
  validates_same_organization :item
  validate :quantity_fits_unit

  # One pack per item is used for ordering.
  before_save { item.item_packs.where.not(id:).where(for_ordering: true).update_all(for_ordering: false) if for_ordering? && will_save_change_to_for_ordering? }

  before_validation { self.name = name.to_s.squish }

  def label = "#{name} (#{Quantity.format(quantity, item)})"

  private

  def quantity_fits_unit
    return unless item && quantity && quantity.round(item.decimal_places) != quantity
    errors.add(:quantity, item.decimal_places.zero? ? "must be a whole number (#{item.name} is counted in whole numbers)" : "allows #{item.decimal_places} decimal places")
  end
end
