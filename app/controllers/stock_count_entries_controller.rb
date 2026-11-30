# Records counting actions. Used by the counting screen (fetch, JSON), the
# offline outbox replay, and (via the same operation) the API and native apps.
class StockCountEntriesController < ApplicationController
  def create
    count = current_organization.stock_counts.find(params[:stock_count_id])
    result = Counts::RecordEntry.call(
      count:, actor: current_membership, client_uuid: params.require(:client_uuid),
      quantity: params[:quantity].presence || 1, mode: params[:mode].presence || "add",
      line: (count.lines.find(params[:line_id]) if params[:line_id].present?),
      item: (current_organization.items.find(params[:item_id]) if params[:item_id].present?),
      location: (current_membership.visible_locations.find(params[:location_id]) if params[:location_id].present?),
      code: params[:code], symbology: params[:symbology], source: params[:source].presence || (params[:code].present? ? "scan" : "manual"),
      recorded_at: params[:recorded_at], sent_at: params[:sent_at], device_id: params[:device_id], packs: packs_param,
      lot_number: params[:lot_number], lot_expires_on: params[:lot_expires_on]
    )
    render json: payload(count, result), status: :ok
  rescue Counts::LotNeeded => e
    # The counting screen asks which lot and sends the entry again with lot_number.
    render json: { status: "lot_needed", message: e.message, item: { id: e.item.id, name: e.item.name },
                   location: { id: e.location.id, name: e.location.path_name }, lots: lot_choices(e.item) }, status: :unprocessable_content
  rescue Counts::Conflict => e
    render json: { status: "conflict", message: e.message }, status: :conflict
  rescue Counts::OutOfScope, ArgumentError => e
    render json: { status: "invalid", message: e.message }, status: :unprocessable_content
  rescue Authorization::NotAuthorized => e
    render json: { status: "forbidden", message: e.message }, status: :forbidden
  end

  private

  # The item's lots, soonest expiry first, to pick from.
  def lot_choices(item) = item.lots.ordered_fefo.limit(30).map { |lot| { number: lot.number, label: lot.label } }

  # { "<pack id>" => count, "each" => count }; validated by Counts::RecordEntry.
  def packs_param = params[:packs].respond_to?(:to_unsafe_h) ? params[:packs].to_unsafe_h : nil

  # "1 case" / "40 cases + 7 loose", for the scan message.
  def packs_label(entry, item)
    names = item.item_packs.to_h { |p| [ p.id.to_s, p.name.downcase ] }
    entry.packs.map { |key, n| key == "each" ? "#{n} loose" : "#{n} #{n == '1' ? names[key] : names[key].to_s.pluralize}" }.join(" + ")
  end

  def payload(count, result)
    count.reload
    data = { status: result.status, message: result.message, replayed: result.replayed,
             progress: { counted: count.counted_lines_count, total: count.lines_count, percent: count.progress_percent } }
    if result.line
      line = result.line.reload
      data[:line] = { id: line.id, item_id: line.item_id, item_name: line.item.name, location_id: line.location_id,
                      location_name: line.location.name, counted_quantity: Quantity.to_api(line.counted_quantity),
                      display: Quantity.format(line.counted_quantity || 0, line.item), status: line.status,
                      added: line.added_during_count?, unit: line.item.unit_label }
    end
    data[:packs] = packs_label(result.entry, result.line.item) if result.entry&.packs.present?
    data[:location] = { id: result.location.id, name: result.location.path_name } if result.location
    data[:unknown_scan] = { id: result.unknown_scan.id, value: result.unknown_scan.value } if result.unknown_scan
    data
  end
end
