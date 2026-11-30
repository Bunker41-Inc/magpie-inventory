# A product that comes in sizes, colours or other options (ADR-034). Each
# variant is an ordinary item, so it has its own SKU, barcode, stock, minimum
# and count lines; the group only says which items belong together and what
# sets each apart ({"Size" => "M", "Colour" => "Black"}).
class ItemGroup < ApplicationRecord
  include TenantScoped

  MAX_OPTIONS = 3
  MAX_VARIANTS = 200

  has_many :items, -> { order(:id) }, dependent: :nullify, inverse_of: :item_group

  validates :name, presence: true, length: { maximum: 150 }
  validate :name_is_unique
  validate :options_make_sense

  scope :ordered, -> { order(Arel.sql("lower(name)")) }

  def active_items = items.select(&:active?)

  # Each option's values in the order the variants were made.
  def values_for(option) = active_items.filter_map { |item| item.variant_options[option] }.uniq

  # Rows and columns for a grid: the last option across, the others down.
  def grid
    across = option_names.last
    down = option_names[0...-1]
    rows = down.empty? ? [ [] ] : down.map { |o| values_for(o) }.then { |lists| lists.first.product(*lists.drop(1)) }
    cells = active_items.index_by { |item| option_names.map { |o| item.variant_options[o] } }
    { down:, across:, rows:, columns: across ? values_for(across) : [], cells: }
  end

  private

  def name_is_unique
    taken = organization && ItemGroup.where(organization_id:).where("lower(name) = ?", name.to_s.downcase).where.not(id:).exists?
    errors.add(:name, "is already used by another product with sizes or colours") if taken
  end

  def options_make_sense
    names = option_names.map(&:to_s).map(&:strip)
    errors.add(:base, "Give the options names, like Size or Colour") if names.empty? || names.any?(&:blank?)
    errors.add(:base, "Up to #{MAX_OPTIONS} options") if names.size > MAX_OPTIONS
    errors.add(:base, "Each option needs its own name") if names.map(&:downcase).uniq.size != names.size
  end
end
