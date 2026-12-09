# Set suggested minimums (ADR-078): every minimum how fast things are used suggests, to check, change and set at once,
# and to put back afterwards. Also takes the one-tap suggestion on an item's page.
class MinimumSuggestionsController < ApplicationController
  before_action -> { authorize!("items.manage") }

  def index
    @filters = params.permit(:category, :vendor, :location, :kind).to_h.symbolize_keys
    @list = Items::SuggestedMinimums.new(current_organization, membership: current_membership, filters: @filters)
  end

  def create
    result = Items::SuggestedMinimums.apply!(current_organization, membership: current_membership, rows: chosen_rows)
    if result.ok?
      notice = result.count.zero? ? "Nothing to change: those minimums were already set." : "#{helpers.pluralize(result.count, 'minimum')} set."
      done = result.count.positive? ? result.batch : nil
      redirect_to return_path(done:), notice:, status: :see_other
    else
      redirect_to return_path, alert: "Nothing was set. #{result.errors.first(3).to_sentence}", status: :see_other
    end
  end

  # Puts back what a batch set, where nobody has changed it since.
  def put_back
    put_back, left = Items::SuggestedMinimums.put_back!(current_organization, membership: current_membership, batch: params[:batch])
    notice = put_back.zero? ? "Nothing to put back." : "#{helpers.pluralize(put_back, 'minimum')} put back as #{put_back == 1 ? 'it was' : 'they were'}."
    notice += " #{helpers.pluralize(left, 'minimum')} changed again since, so #{left == 1 ? 'it was' : 'they were'} left." if left.positive?
    redirect_to return_path, notice:, status: :see_other
  end

  private

  # { key => { apply, min_quantity, reorder_quantity } } for each row of the form.
  def chosen_rows
    rows = params.fetch(:rows, {})
    rows.keys.index_with { |key| rows.fetch(key).permit(:apply, :min_quantity, :reorder_quantity).to_h }
  end

  # Back to the item a one-tap suggestion came from, or to the list with its filters.
  def return_path(done: nil)
    if params[:return_to] == "item" && (key = Array(params[:rows]&.keys).first || params[:item_id])
      item = current_organization.items.find_by(id: key.to_s.split("-").first)
      return item_path(item, done:, anchor: done ? nil : "usage") if item
    end
    minimum_suggestions_path(params.permit(:category, :vendor, :location, :kind).to_h.merge(done:).compact_blank)
  end
end
