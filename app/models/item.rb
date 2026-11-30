class Item < ApplicationRecord
  include TenantScoped
  include Archivable

  TYPES = { "consumable" => "Stocked item", "equipment" => "Tool or equipment" }.freeze
  PHOTO_TYPES = %w[image/png image/jpeg image/webp image/gif image/heic image/heif].freeze
  ATTACHMENT_TYPES = %w[
    application/pdf text/plain text/csv image/png image/jpeg image/webp
    application/vnd.openxmlformats-officedocument.wordprocessingml.document
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
    application/msword application/vnd.ms-excel
  ].freeze
  MAX_PHOTOS = 10
  MAX_PHOTO_SIZE = 10.megabytes
  MAX_ATTACHMENT_SIZE = 25.megabytes

  belongs_to :folder, optional: true
  belongs_to :category, optional: true
  belongs_to :unit, optional: true
  belongs_to :vendor, optional: true
  # Sizes and colours (ADR-034): one variant of a product.
  belongs_to :item_group, optional: true, inverse_of: :items
  belongs_to :created_by, class_name: "User", optional: true

  has_many :item_barcodes, -> { order(:id) }, dependent: :delete_all, inverse_of: :item
  has_many :item_packs, -> { order(:quantity, :name) }, dependent: :delete_all, inverse_of: :item # after barcodes, which reference them
  has_many :item_tags, dependent: :delete_all
  has_many :tags, -> { order(:name) }, through: :item_tags
  has_many :lots, dependent: :restrict_with_error
  has_many :item_units, -> { order(:serial_number) }, dependent: :restrict_with_error
  has_many :stock_levels, dependent: :restrict_with_error
  has_many :reorder_levels, dependent: :delete_all
  has_many :kit_lines, dependent: :delete_all
  has_many :stock_movements, dependent: :restrict_with_error
  has_many :favorites, dependent: :delete_all
  has_many :recent_views, dependent: :delete_all
  # Only items that never held stock can be deleted; their unapplied requests go too.
  has_many :adjustment_requests, dependent: :delete_all

  has_many_attached :photos do |photo|
    photo.variant :thumb, resize_to_fill: [ 160, 160 ], format: :webp, preprocessed: false
    photo.variant :medium, resize_to_limit: [ 800, 800 ], format: :webp, preprocessed: false
  end
  has_many_attached :attachments

  accepts_nested_attributes_for :item_barcodes, allow_destroy: true, reject_if: ->(a) { a["value"].blank? && a["id"].blank? }

  normalizes :name, with: ->(n) { n.to_s.strip.squeeze(" ") }
  normalizes :sku, with: ->(s) { s.to_s.strip.presence }

  validates :name, presence: true, length: { maximum: 190 }
  validates :sku, length: { maximum: 64 }, uniqueness: { scope: :organization_id, case_sensitive: false, allow_nil: true }
  validates :item_type, inclusion: { in: TYPES.keys }
  validates :cost, :price, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :min_quantity, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :reorder_quantity, numericality: { greater_than: 0 }, allow_nil: true
  validates :description, length: { maximum: 5000 }
  validate { errors.add(:part_numbers, "can hold up to 20, each up to 64 characters") if part_numbers.size > 20 || part_numbers.any? { |p| p.length > 64 } }
  validates :notes, length: { maximum: 10_000 }
  validates_same_organization :folder, :category, :unit, :vendor, :item_group
  validate :serialized_and_lots_exclusive
  validate :tracking_locked_once_stock_moves, on: :update
  validate :custom_fields_are_valid
  validate(on: :create) { errors.add(:base, "Your plan allows #{organization.entitlement(:items)} items. Upgrade to add more.") if organization && !organization.within_limit?(:items) }
  validate :photos_are_acceptable
  validate :attachments_are_acceptable

  before_validation :assign_identifiers, on: :create
  before_validation :apply_pending_tags
  before_validation { self.track_lots = true if track_expiry? }

  scope :ordered, -> { order(:name, :id) }
  scope :low_stock, -> { where.not(min_quantity: nil).where("items.quantity_on_hand <= items.min_quantity") }
  scope :out_of_stock, -> { where("items.quantity_on_hand <= 0") }
  # Low across the organization, or at or below a location's minimum (`levels` limits which locations count).
  scope :low_anywhere, ->(levels = ReorderLevel.all) { where(id: Item.low_stock.select(:id)).or(where(id: levels.below_minimum.select(:item_id))) }
  scope :in_stock, -> { where("items.quantity_on_hand > 0") }
  scope :tagged, ->(tag_ids) { where(id: ItemTag.where(tag_id: tag_ids).select(:item_id)) }
  scope :in_folder_tree, ->(folder) { where(folder_id: Folder.subtree_of(folder).select(:id)) }
  scope :stocked_at, ->(location) {
    where(id: StockLevel.where(location_id: Location.subtree_of(location).select(:id)).where.not(quantity: 0).select(:item_id))
  }

  # Full-text + fuzzy + exact-code search. Barcode, label code and serial
  # number matches are exact (after normalization) so scans never fuzzy-match.
  scope :search, ->(query) {
    query = query.to_s.strip.first(200)
    next all if query.blank?
    words = query.downcase.scan(/[[:alnum:]]+/).first(8)
    tsquery = words.map { |w| "#{w}:*" }.join(" & ")
    candidates = Barcodes::Normalizer.lookup_candidates(query)
    like = "%#{sanitize_sql_like(query)}%"
    where(<<~SQL.squish, tsquery:, like:, code: PublicCode.normalize(query), candidates:, serial: query.downcase)
      (:tsquery <> '' AND items.search_vector @@ to_tsquery('simple', :tsquery))
      OR items.name ILIKE :like OR items.sku ILIKE :like OR items.code = :code OR items.vendor_sku ILIKE :like
      OR EXISTS (SELECT 1 FROM unnest(items.part_numbers) part WHERE part ILIKE :like)
      OR items.id IN (SELECT item_id FROM item_barcodes b WHERE b.organization_id = items.organization_id AND b.lookup_value IN (:candidates))
      OR items.id IN (SELECT item_id FROM item_units u WHERE u.organization_id = items.organization_id AND lower(u.serial_number) = :serial)
    SQL
  }

  def to_s = name
  # Other numbers the part goes by (OEM, aftermarket, superseded), as typed: "A, B; C".
  def part_numbers_text = part_numbers.join(", ")
  def part_numbers_text=(text)
    self.part_numbers = text.to_s.split(/[,;\n]/).map(&:strip).compact_blank.uniq(&:downcase)
  end
  # "Black / M" for a variant; nil otherwise.
  def variant_label = item_group && item_group.option_names.filter_map { |o| variant_options[o] }.join(" / ").presence

  def type_label = TYPES[item_type]
  def equipment? = item_type == "equipment"
  def consumable? = item_type == "consumable"

  def decimal_places = unit&.decimal_places || 0
  def quantity_step = unit&.step || 1
  def unit_label = unit&.abbreviation || "ea"

  def low_stock? = min_quantity.present? && quantity_on_hand <= min_quantity
  def out_of_stock? = quantity_on_hand <= 0

  # The pack purchase orders default to (ADR-026).
  def order_pack = item_packs.find(&:for_ordering?)

  def stock_state
    if out_of_stock? then :out
    elsif low_stock? then :low
    else :ok
    end
  end

  def value = cost ? quantity_on_hand * cost : nil

  def primary_photo = photos.first

  def has_movements? = persisted? && stock_movements.exists?

  def tag_names = @pending_tag_names || item_tags.map { |it| it.tag.name }

  # Accepts a comma-separated string or array; creates tags in this organization.
  # Applied before validation so it works regardless of attribute order.
  def tag_names=(names)
    @pending_tag_names = (names.is_a?(String) ? names.split(",") : Array(names)).map { |n| n.to_s.strip.squeeze(" ") }.compact_blank.uniq(&:downcase)
    apply_pending_tags if organization
  end

  # Assigns custom field values from form params keyed by definition id.
  def custom_field_values=(values)
    defs = organization.custom_field_definitions.index_by(&:key)
    merged = custom_fields.dup
    values.to_h.each do |key, raw|
      definition = defs[key.to_s] or next
      cast = definition.cast(raw)
      cast.nil? ? merged.delete(definition.key) : merged[definition.key] = cast
    end
    self.custom_fields = merged
  end

  def custom_field_value(definition) = custom_fields[definition.key]

  def barcode_values = item_barcodes.map(&:value)

  def favorited_by?(user) = favorites.exists?(user_id: user.id)

  # Copies catalog details (never stock, serials, lots or barcodes).
  def duplicate(name: nil)
    copy = dup
    copy.assign_attributes(name: name || "#{self.name} (copy)", number: nil, code: nil, sku: nil,
                           quantity_on_hand: 0, archived_at: nil, created_at: nil, updated_at: nil)
    copy.tag_names = tag_names # builds join rows that carry the tenant id
    copy
  end

  private

  def apply_pending_tags
    return unless @pending_tag_names && organization
    names, @pending_tag_names = @pending_tag_names, nil
    wanted = names.map do |n|
      organization.tags.where("lower(name) = ?", n.downcase).first || Tag.new(organization:, name: n)
    end
    # Build join rows explicitly so they carry the tenant id.
    self.item_tags = wanted.map do |tag|
      item_tags.find { |it| it.tag_id && it.tag_id == tag.id } || ItemTag.new(organization:, tag:)
    end
  end

  def assign_identifiers
    self.number ||= organization&.next_number("item")
    self.code ||= loop do
      candidate = PublicCode.generate("I")
      break candidate unless Item.exists?(code: candidate)
    end
  end

  def serialized_and_lots_exclusive
    errors.add(:serialized, "can't be combined with lot tracking") if serialized? && track_lots?
  end

  def tracking_locked_once_stock_moves
    locked = %w[serialized track_lots unit_id] & changed
    return if locked.empty? || !has_movements?
    locked.each { |attr| errors.add(attr.delete_suffix("_id").to_sym, "can't be changed after stock has been recorded") }
  end

  def custom_fields_are_valid
    return if organization.nil?
    organization.custom_field_definitions.active.each do |definition|
      if (message = definition.error_for(custom_fields[definition.key]))
        errors.add(:base, "#{definition.name} #{message}")
      end
    end
  end

  def photos_are_acceptable
    errors.add(:photos, "are limited to #{MAX_PHOTOS}") if photos.size > MAX_PHOTOS
    photos.each do |photo|
      next unless photo.blob&.new_record? || photo.new_record?
      errors.add(:photos, "must be PNG, JPEG, WebP, GIF or HEIC") unless PHOTO_TYPES.include?(photo.blob.content_type)
      errors.add(:photos, "must be smaller than 10 MB") if photo.blob.byte_size > MAX_PHOTO_SIZE
    end
  end

  def attachments_are_acceptable
    attachments.each do |file|
      next unless file.blob&.new_record? || file.new_record?
      errors.add(:attachments, "must be PDF, text, CSV, image, Word or Excel files") unless ATTACHMENT_TYPES.include?(file.blob.content_type)
      errors.add(:attachments, "must be smaller than 25 MB") if file.blob.byte_size > MAX_ATTACHMENT_SIZE
    end
  end
end
