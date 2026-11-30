# Codes scanned during a count that didn't match an item (Counts::FoundCodes).
# Naming one creates or links the item and counts what was scanned.
class StockCountFoundCodesController < ApplicationController
  before_action :set_count
  rescue_from Counts::Error, ActiveRecord::RecordInvalid, with: :found_code_error

  # The panel on the counting and review screens; reloaded after unknown scans.
  def show
    render partial: "stock_counts/found_codes", locals: { count: @count }
  end

  def create_item
    item = Counts::FoundCodes.create_item!(count: @count, actor: current_membership, value: params.require(:code), name: params[:name],
                                           location: chosen_location, unit: chosen_unit)
    done "Added #{item.name} and counted #{helpers.qty(scanned_quantity(item), item)}."
  end

  def link
    item = current_organization.items.find_by(id: params[:item_id])
    Counts::FoundCodes.link!(count: @count, actor: current_membership, value: params.require(:code), item:, location: chosen_location)
    done "Linked #{params[:code]} to #{item.name} and counted #{helpers.qty(scanned_quantity(item), item)}."
  end

  def dismiss
    Counts::FoundCodes.dismiss!(count: @count, actor: current_membership, value: params.require(:code))
    done "Ignored #{params[:code]}. Nothing was counted for it."
  end

  private

  def set_count
    @count = current_organization.stock_counts.find(params[:stock_count_id])
    visible = can?("counts.manage") || can?("counts.approve") || @count.counter?(current_membership)
    raise ActiveRecord::RecordNotFound unless visible
  end

  def chosen_location = params[:location_id].present? ? current_organization.locations.find(params[:location_id]) : nil
  def chosen_unit = params[:unit_id].present? ? current_organization.units.find(params[:unit_id]) : nil

  def scanned_quantity(item)
    @count.unknown_scans.where(value: params[:code], resolved_item: item).sum(:quantity)
  end

  def done(message)
    redirect_back fallback_location: stock_count_path(@count), notice: message, status: :see_other
  end

  def found_code_error(exception)
    message = exception.respond_to?(:record) ? exception.record.errors.full_messages.to_sentence : exception.message
    redirect_back fallback_location: stock_count_path(@count), alert: message, status: :see_other
  end
end
