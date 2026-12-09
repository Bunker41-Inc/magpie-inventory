module Items
  # Where most of each item is, among the places someone can see, and how many other places have some: what a search
  # result says, so "how many oil filters, and where?" needs no item opened (ADR-073). Two queries for any number of
  # items.
  class MainPlaces
    Place = Data.define(:location, :quantity, :others)

    # { item id => Place } for the items with stock where the member can see.
    def self.for(items, membership:)
      ids = items.map(&:id)
      return {} if ids.empty?
      levels = StockLevel.where(organization_id: membership.organization_id, item_id: ids).where("stock_levels.quantity > 0")
      levels = levels.where(location_id: membership.visible_locations.select(:id)) if membership.restricted_to_locations?
      by_item = levels.group(:item_id, :location_id).sum(:quantity).group_by { |(item_id, _), _| item_id }
      best = by_item.transform_values { |rows| rows.max_by { |(_, location_id), quantity| [ quantity, -location_id ] } }
      locations = Location.where(id: best.values.map { |(_, location_id), _| location_id }).index_by(&:id)
      best.to_h do |item_id, ((_, location_id), quantity)|
        [ item_id, Place.new(location: locations[location_id], quantity:, others: by_item[item_id].size - 1) ]
      end
    end
  end
end
