class ItemBarcode < ApplicationRecord
  include TenantScoped

  SYMBOLOGIES = %w[qr_code code_128 code_39 code_93 upc_a upc_e ean_8 ean_13 itf data_matrix pdf_417 aztec codabar other].freeze

  belongs_to :item, touch: true # so offline devices and the API changes feed hear of it (ADR-048)
  belongs_to :item_pack, optional: true # a barcode printed on a pack counts the whole pack (ADR-026)

  validates :value, presence: true, length: { maximum: Barcodes::Normalizer::MAX_LENGTH }
  validates :lookup_value, uniqueness: { scope: :organization_id, message: "is already linked to another item" }
  validates :symbology, inclusion: { in: SYMBOLOGIES }, allow_nil: true
  validates_same_organization :item
  validate { errors.add(:item_pack, "must be one of this item's packs") if item_pack && item_pack.item_id != item_id }

  before_validation do
    self.value = Barcodes::Normalizer.clean(value)
    self.symbology = symbology.presence
    self.lookup_value = Barcodes::Normalizer.lookup_value(value, symbology:)
  end
end
