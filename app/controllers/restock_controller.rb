# Restock my van (ADR-034): what a van (or any place with its own minimums,
# ADR-025) is short of, and where there's spare to top it up from, moved in a
# tap per item or all at once. Moves go through Inventory::Transfer.
class RestockController < ApplicationController
  Need = Data.define(:item, :on_hand, :min, :quantity, :source, :available, :lot)

  before_action -> { authorize!("stock.move") }
  before_action :load_context

  def show
    offline_screen!("restock", places: @movable.map(&:id), place_id: @place&.id)
  end

  def create
    return redirect_to(restock_path, status: :see_other) unless @place
    chosen = params[:item_id].present? ? @needs.select { |n| n.item.id == params[:item_id].to_i } : @needs
    key = idempotency_key_param("restock")
    moved, problems = [], []
    chosen.each do |need|
      next unless need.source
      amount = (Quantity.parse(params[:quantity].to_s) if params[:item_id].present? && params[:quantity].present?) || need.quantity
      transfer = Inventory::Transfer.new(quantity: amount.to_s("F"))
      transfer.assign_attributes(organization: current_organization, actor: current_membership, item: need.item, from_location: need.source,
                                 to_location: @place, lot: need.lot, idempotency_key: "#{key}:#{need.item.id}")
      if transfer.save
        moved << "#{helpers.qty(amount, need.item)} #{need.item.name}"
      else
        problems << "#{need.item.name}: #{transfer.errors.full_messages.to_sentence}"
      end
    end
    flash[:alert] = problems.to_sentence if problems.any?
    flash[:notice] = "Moved #{moved.to_sentence} to #{helpers.location_short_label(@place)}." if moved.any?
    redirect_to restock_path(location_id: @place.id), status: :see_other
  end

  private

  def load_context
    @movable = current_membership.visible_locations.active.ordered.select { |l| can?("stock.move", location: l) }
    @places = places_with_minimums
    @place = @places.find { |l| l.id == params[:location_id].to_i } || @places.find { |l| l.id == session[:restock_location_id] } || @places.first
    session[:restock_location_id] = @place&.id
    @needs = @place ? needs_for(@place) : []
  end

  # Places this person can stock that have their own minimums, vans first.
  def places_with_minimums
    ids = ReorderLevel.where(organization: current_organization).current.where(location_id: @movable.map(&:id)).distinct.pluck(:location_id)
    @movable.select { |l| ids.include?(l.id) }.sort_by { |l| [ l.kind == "vehicle" ? 0 : 1, l.path_name ] }
  end

  def needs_for(place)
    inside = Location.subtree_of(place).pluck(:id)
    sources = @movable.reject { |l| inside.include?(l.id) }
    levels = ReorderLevel.where(organization: current_organization, location: place).current.below_minimum.with_on_hand.includes(:item).to_a
    spare = StockLevel.where(organization: current_organization, item_id: levels.map(&:item_id), location_id: sources.map(&:id))
                      .where("quantity > 0").includes(:location, :lot).group_by(&:item_id)
    levels.filter_map do |level|
      wanted = level.suggested_quantity(on_hand: level.on_hand)
      next if wanted <= 0
      best = level.item.serialized? ? nil : spare.fetch(level.item_id, []).max_by(&:quantity)
      Need.new(item: level.item, on_hand: level.on_hand, min: level.min_quantity, quantity: best ? [ wanted, best.quantity ].min : wanted,
               source: best&.location, available: best&.quantity, lot: best&.lot)
    end.sort_by { |n| [ n.source ? 0 : 1, n.item.name.downcase ] }
  end
end
