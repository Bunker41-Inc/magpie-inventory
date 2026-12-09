# The shopping list (ShoppingList, ADR-080), for a business without purchase orders: what's low or out and how much to
# buy, by store. Ticked off on the phone as things go in the basket (the device remembers the ticks), then "Add what I
# bought" records each ticked line as received, one stock change per item, all or nothing, with Undo in the toast
# (ADR-076). With purchase orders on, What to reorder does this job instead.
class ShoppingListsController < ApplicationController
  before_action -> { authorize!("stock.adjust") }
  before_action :load_list

  def show
    @cleared = flash[:shopping_list_bought].present?
  end

  def create
    return redirect_to(shopping_list_path, status: :see_other) if @purchasing
    @errors = []
    adjustments = []
    key = idempotency_key_param("shopping")
    ActiveRecord::Base.transaction do
      bought.each do |line_key, item, place|
        quantity = params.dig(:quantities, line_key).to_s
        adjustment = Inventory::Adjustment.new(change: "add", reason: "receipt", quantity:, note: "Shopping list",
                                               lot_number: params.dig(:lot_numbers, line_key).presence, lot_expires_on: params.dig(:lot_expires, line_key).presence,
                                               require_expiry: item.track_expiry?)
        adjustment.assign_attributes(organization: current_organization, actor: current_membership, item:, location: place, idempotency_key: "#{key}:#{line_key}")
        if item.track_lots? && adjustment.lot_number.blank?
          @errors << "#{item.name}: enter the lot number."
        elsif !adjustment.save
          @errors << "#{item.name}: #{adjustment.errors.full_messages.to_sentence}"
        end
        adjustments << adjustment
      end
      raise ActiveRecord::Rollback if @errors.any?
    end
    @errors << "Tick what you bought first." if adjustments.empty?
    return render(:show, status: :unprocessable_content) if @errors.any?

    offer_undo(adjustments)
    flash[:shopping_list_bought] = true
    redirect_to shopping_list_path, notice: bought_message(adjustments), status: :see_other
  end

  private

  def load_list
    @purchasing = current_organization.feature?("purchasing")
    return if @purchasing
    @places = current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }
    @list = ShoppingList.new(current_organization, membership: current_membership, places: @places, habits: stock_habits)
  end

  # [line key, item, place] for each ticked line: the item, and the place the form says it goes to, if this person
  # can add stock there. A line can be bought after it has left the list (someone else restocked meanwhile).
  def bought
    keys = Array(params[:bought]).map(&:to_s).uniq.select { |k| k.match?(/\A\d+-\d*\z/) }
    items = current_organization.items.active.where(id: keys.map(&:to_i), serialized: false).index_by(&:id)
    keys.filter_map do |line_key|
      item = items[line_key.to_i]
      place = @places.find { |p| p.id == params.dig(:places, line_key).to_i } || @list.find(line_key)&.destination
      [ line_key, item, place ] if item && place
    end
  end

  def bought_message(adjustments)
    names = adjustments.map { |a| "#{helpers.qty(Quantity.parse(a.quantity), a.item)} #{a.item.name}" }
    message = "Added #{names.size > 3 ? "#{names.first(3).join(', ')} and #{names.size - 3} more" : names.to_sentence(last_word_connector: ' and ')}."
    pending = adjustments.count(&:pending_approval?)
    message += " #{pending == 1 ? '1 item waits' : "#{pending} items wait"} for approval." if pending.positive?
    message
  end
end
