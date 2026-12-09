# The records the help screenshots open (script/help_screenshots.rb), found by what they are, not by id: ids change
# with every reseed of the demo data, these don't. Prints them as JSON:
#
#   bin/rails runner script/help_screenshot_ids.rb
kestrel = Organization.find_by!(slug: "kestrel-steel")
cafe = User.find_by!(email: "cafe.owner@example.com").memberships.first!.organization
clothing = User.find_by!(email: "clothing.owner@example.com").memberships.first!.organization
items = kestrel.items.order(:id)

def one!(scope, what) = scope.first || abort("help screenshots: no #{what} in the demo data")

stores = kestrel.locations.find_by!(name: "Heavy Diesel Stores")
aisle = kestrel.locations.find_by!(parent: stores, name: "Aisle 03")
# A van with a minimum it's below: the adapter the reorder guide shows.
# A delivery still in Receiving, waiting to be put away (Purchasing::PutAway, ADR-075). The demo data has one only once
# an ordered purchase order has been received into Receiving; without one, the put-away shot is skipped.
demo = kestrel.memberships.joins(:user).find_by!(users: { email: "demo@example.com" })
put_away = kestrel.purchase_orders.where(id: Receipt.where(received_at: Purchasing::PutAway::RECENT.ago..).select(:purchase_order_id))
                  .order(number: :desc).find { |po| Purchasing::PutAway.new(po:, membership: demo).lines.any? }
low_on_a_van = kestrel.reorder_levels.joins(:location, :item).merge(ReorderLevel.current.below_minimum)
                      .where(locations: { kind: "vehicle" }).where("items.name ILIKE ?", "%adapter%").order(:id)
# One of the counter's fast movers (db/seeds/heavy_diesel_operations.rb) that runs out within a month at the rate
# it's used (ADR-078), for the forecasting guide; without one, its shot is skipped.
fast_movers = kestrel.count_templates.find_by(name: "Weekly count: counter fast movers")&.scope&.fetch("item_ids", nil) || []
rates = UsageRate.where(organization_id: kestrel.id, location_id: nil, item_id: fast_movers).known.pluck(:item_id, :daily_rate).to_h
running_out = items.where(id: rates.keys).where("quantity_on_hand > 0").find { |item| (8..30).cover?(item.quantity_on_hand / rates[item.id]) }

ids = {
  "fluid" => one!(items.where("items.name ILIKE ?", "%transmission fluid%").where(id: ItemPack.select(:item_id)), "transmission fluid in packs"),
  "o_ring" => one!(items.where("items.name ILIKE ?", "%o-ring%").where.not(custom_fields: {}), "O-ring with custom fields"),
  "anti_seize" => one!(items.where("items.name ILIKE ?", "%anti-seize%").where(id: kestrel.lots.select(:item_id)), "anti-seize with lots"),
  "lifeline" => one!(items.where("items.name ILIKE ?", "%lifeline%").where(id: ItemUnit.select(:item_id)), "lifeline with serial numbers"),
  "oil_filter" => one!(items.where("items.name ILIKE ?", "oil filter%"), "oil filter"),
  "grease" => one!(items.where("items.name ILIKE ?", "%grease%").where(id: kestrel.lots.select(:item_id)), "lot-tracked grease"),
  "adapter" => one!(low_on_a_van, "adapter low on a van")&.item_id,
  "multimeter" => one!(items.where("items.name ILIKE ?", "%multimeter%"), "digital multimeter"),
  "aisle_03" => aisle,
  "spot_check" => one!(kestrel.stock_counts.where(status: "in_progress").order(:number), "count in progress"),
  "last_count" => one!(kestrel.stock_counts.where(status: "completed").order(number: :desc), "completed count"),
  "weekly_counts" => one!(kestrel.count_templates.where(frequency: "weekly").order(:id), "weekly count schedule"),
  "approval" => one!(kestrel.adjustment_requests.where(status: "pending").order(:id), "stock change waiting for approval"),
  "approved_removal" => one!(kestrel.stock_transactions.where(source_type: "AdjustmentRequest").order(:id), "approved removal"),
  "po_draft" => one!(kestrel.purchase_orders.where(status: "draft").order(:number), "draft purchase order"),
  "po_waiting" => one!(kestrel.purchase_orders.where(status: "pending_approval").order(:number), "purchase order waiting for approval"),
  "po_ordered" => one!(kestrel.purchase_orders.where(status: "ordered").where(id: PurchaseOrderLine.select(:purchase_order_id)).order(number: :desc), "ordered purchase order"),
  "po_put_away" => put_away&.id,
  "running_out" => running_out&.id,
  "vendor" => kestrel.vendors.find_by!(name: "Northern Filtration Supply"),
  # Loaners come back partly by chance in the demo data; without wheel chocks partly returned, the check-in shot is skipped.
  "chocks_out" => kestrel.checkouts.joins(:item).where(status: "partially_returned").where("items.name ILIKE ?", "%chock%").order(:id).first&.id,
  "borrower" => one!(kestrel.people.where(id: kestrel.checkouts.select(:person_id)).order(:id), "person with check-outs"),
  "cafe_crew" => cafe.roles.find_by!(key: "crew"),
  "classic_tee" => clothing.item_groups.find_by!(name: "Classic tee"),
  "manager" => kestrel.roles.find_by!(key: "manager")
}
# The references some steps and descriptions quote, then the ids.
refs = ids.slice("spot_check", "last_count", "approval", "po_draft", "po_waiting", "po_ordered")
          .to_h { |key, record| [ "#{key}_ref", record.reference ] }
ids = ids.transform_values { |record| record.respond_to?(:id) ? record.id : record }.merge(refs)
ids["label_items"] = items.joins(:item_barcodes).distinct.limit(3).pluck(:id).map { |id| "item_ids[]=#{id}" }.join("&")
ids["oil_filter_code"] = items.find(ids["oil_filter"]).code # typed on the Scan page

puts ids.to_json
