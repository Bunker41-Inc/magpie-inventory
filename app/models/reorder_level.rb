# Minimum (and the usual reorder quantity) for one item at one location
# (ADR-025). Stock at the location includes everything inside it, so a
# minimum on "Van 3" covers the bins in the van. The item's own min_quantity
# is the organization-wide minimum and is checked separately.
class ReorderLevel < ApplicationRecord
  include TenantScoped

  # The item's stock at the level's location and every location inside it.
  ON_HAND_SQL = <<~SQL.squish.freeze
    SELECT COALESCE(SUM(sl.quantity), 0) FROM stock_levels sl
    JOIN locations sub ON sub.id = sl.location_id
    WHERE sl.organization_id = reorder_levels.organization_id AND sl.item_id = reorder_levels.item_id
      AND (sub.id = reorder_levels.location_id OR reorder_levels.location_id = ANY(sub.ancestor_ids))
  SQL

  belongs_to :item
  belongs_to :location

  validates :min_quantity, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :reorder_quantity, numericality: { greater_than: 0 }, allow_nil: true
  validates :location_id, uniqueness: { scope: :item_id, message: "already has a minimum for this item" }
  validates_same_organization :item, :location

  # Adds `on_hand` to each loaded level (one query instead of one per level).
  scope :with_on_hand, -> { select("reorder_levels.*", "(#{ON_HAND_SQL}) AS on_hand") }
  scope :below_minimum, -> { where("(#{ON_HAND_SQL}) <= reorder_levels.min_quantity") }
  # String conditions, so `includes` stays a preload and keeps the on_hand select.
  scope :current, -> { joins(:item, :location).where("items.archived_at IS NULL AND locations.archived_at IS NULL") }
  scope :visible_to, ->(membership) { membership.restricted_to_locations? ? where(location_id: membership.visible_locations.select(:id)) : all }

  after_commit :check_alerts, on: %i[create update]
  # A place with its own minimum gets its own usage rate (ADR-078).
  after_create_commit { UsageRatesJob.perform_later(organization_id, [ item_id ]) }
  after_destroy_commit :resolve_alerts
  after_destroy_commit { SyncTombstone.record!(self) } # devices forget it (Offline::Catalog)

  def self.alert_keys(item_id, location_id) = [ "low_stock:#{item_id}:at:#{location_id}", "out_of_stock:#{item_id}:at:#{location_id}" ]

  def on_hand
    return self[:on_hand].to_d if has_attribute?(:on_hand)
    @on_hand ||= location.stock_in_subtree.where(item_id:).sum(:quantity)
  end

  def low? = on_hand <= min_quantity
  def out? = on_hand <= 0

  def stock_state
    if out? then :out
    elsif low? then :low
    else :ok
    end
  end

  # What to order for this location: its usual reorder quantity, or the
  # shortfall if that is more. Not the item's organization-wide reorder
  # quantity, which is sized for every location together. `on_hand` can be
  # given to plan with stock that's about to move (Inventory::Rebalance). `usual` stands in for a reorder quantity the
  # place doesn't have (What to reorder passes a few weeks' use there, ADR-078).
  def suggested_quantity(incoming: 0, on_hand: self.on_hand, usual: reorder_quantity)
    shortfall = min_quantity - (on_hand + incoming)
    return 0 if shortfall.negative?
    [ usual || 0, shortfall.ceil(item.decimal_places) ].max
  end

  private

  def check_alerts = StockAlertsJob.perform_later(organization_id, [ item_id ])

  def resolve_alerts
    self.class.alert_keys(item_id, location_id).each { |key| Alerts::Evaluator.resolve!(organization, key) }
  end
end
