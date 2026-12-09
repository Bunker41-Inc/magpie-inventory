class Location < ApplicationRecord
  include TenantScoped
  include Archivable
  include Tree

  KINDS = {
    "warehouse" => { label: "Warehouse", icon: "building-warehouse" },
    "store" => { label: "Store", icon: "building-store" },
    "building" => { label: "Building", icon: "building" },
    "room" => { label: "Room", icon: "door" },
    "area" => { label: "Area", icon: "map-pin" },
    "aisle" => { label: "Aisle", icon: "columns" },
    "shelf" => { label: "Shelf", icon: "layout-rows" },
    "bin" => { label: "Bin", icon: "box" },
    "vehicle" => { label: "Vehicle", icon: "truck" },
    "job_site" => { label: "Job site", icon: "helmet" },
    "other" => { label: "Other", icon: "map-pin" }
  }.freeze

  # Words in a place's name that say what kind it is, checked in order:
  # "Van 1" is a vehicle, "Walk-in cooler" a room, "Shelf A1" a shelf. Used
  # for places an import creates and, in the form, to preselect the type as
  # the name is typed (location_kind_controller), so nobody has to file a
  # cooler under "Warehouse". Plain word lists: the browser builds the same
  # regular expressions from them.
  KIND_HINTS = [
    [ "vehicle", %w[van vans truck trucks vehicle car trailer ute pickup forklift] ],
    [ "warehouse", %w[warehouse depot] ],
    [ "aisle", %w[aisle row] ],
    [ "shelf", %w[shelf shelves rack racks shelving] ],
    [ "bin", %w[bin bins box tote drawer cage cabinet crate locker] ],
    [ "job_site", %w[site jobsite job project] ],
    [ "room", %w[room closet cupboard office garage basement cooler freezer fridge walk-in pantry storage storeroom bar kitchen stockroom backroom janitor custodial] ],
    [ "store", %w[store storefront showroom] ],
    [ "building", %w[building shop workshop school elementary hall plant house church campus] ],
    [ "area", %w[area zone bay yard dock floor corner mezzanine] ]
  ].freeze

  def self.guess_kind(name, parent: nil)
    words = name.to_s.downcase.scan(/[a-z][a-z-]*/)
    KIND_HINTS.each { |kind, hints| return kind if words.intersect?(hints) }
    parent ? "area" : "building"
  end

  has_many :stock_levels, dependent: :restrict_with_error
  has_many :reorder_levels, dependent: :delete_all
  has_many :item_units, dependent: :restrict_with_error
  has_many :adjustment_requests, dependent: :delete_all # unapplied requests; locations with history can't be deleted

  validates :name, presence: true, length: { maximum: 100 },
                   uniqueness: { scope: [ :organization_id, :parent_id ], case_sensitive: false }
  validates :kind, inclusion: { in: KINDS.keys }
  validates :code, presence: true, uniqueness: true

  before_validation :assign_code, on: :create
  # Archiving or restoring a location closes or reopens its minimum alerts (ADR-025).
  after_update_commit -> { StockAlertsJob.perform_later(organization_id, reorder_levels.pluck(:item_id)) if reorder_levels.exists? }, if: :saved_change_to_archived_at?
  validate :cannot_archive_with_stock, if: -> { archived_at_changed? && archived_at.present? }
  validate(on: :create) { errors.add(:base, "Your plan allows #{organization.entitlement(:locations)} locations. Upgrade to add more.") if organization && !organization.within_limit?(:locations) }

  # Each place, then the places inside it, each level by position and then name, with numbers in names counting up
  # ("Aisle 2" before "Aisle 10", magpie_natural_key): the order of every list of places to choose from (ADR-073).
  scope :ordered, -> {
    reorder(Arel.sql(<<~SQL.squish))
      ARRAY(SELECT (lpad(p.position::text, 10, '0') || ' ' || magpie_natural_key(p.name)) COLLATE "C"
            FROM unnest(locations.ancestor_ids || locations.id) WITH ORDINALITY AS a(id, n)
            JOIN locations p ON p.id = a.id ORDER BY a.n), locations.id
    SQL
  }

  def kind_label = KINDS.dig(kind, :label)
  def icon = KINDS.dig(kind, :icon)

  def stock_in_subtree
    StockLevel.where(organization_id:, location_id: subtree.select(:id))
  end

  def total_quantity = stock_in_subtree.sum(:quantity)

  private

  def assign_code
    self.code ||= loop do
      candidate = PublicCode.generate("L")
      break candidate unless Location.exists?(code: candidate)
    end
  end

  def cannot_archive_with_stock
    errors.add(:base, "Move or remove the stock in this location before archiving it") if stock_in_subtree.where.not(quantity: 0).exists?
  end
end
