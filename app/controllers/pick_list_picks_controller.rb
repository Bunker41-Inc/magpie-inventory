# Records picks (typed quantity, +/- or scan-to-pick). JSON for the picking
# screen; never changes stock until the list is completed. Serialized lines
# are picked by serial number (scanned, or chosen: unit_id) and lot-tracked
# lines can switch lot (lot_id) (ADR-030).
class PickListPicksController < ApplicationController
  requires_feature :pick_lists

  def create
    list = current_organization.pick_lists.find(params[:pick_list_id])
    line, unit = find_line(list)
    return render(json: { status: "unknown", message: @unknown || "#{params[:code]} isn't on this pick list." }, status: :unprocessable_content) unless line
    if params[:lot_id].present?
      Picking::Workflow.choose_lot!(list:, actor: current_membership, line:, lot: Lot.where(organization: current_organization).find_by(id: params[:lot_id]))
    else
      Picking::Workflow.pick!(list:, actor: current_membership, line:, quantity: params[:quantity].presence || 1, mode: params[:mode].presence || "add", unit:)
    end
    line.reload
    render json: { status: "ok", progress: list.reload.progress_percent, html: (line_html(list, line) if line.tracked?),
                   line: { id: line.id, picked: Quantity.to_api(line.quantity_picked), requested: Quantity.to_api(line.quantity_requested), item_name: line.item.name,
                           done: line.done?, serial: unit&.serial_number, lot: line.lot&.number } }
  rescue Picking::Error => e
    render json: { status: "invalid", message: e.message }, status: :unprocessable_content
  rescue Authorization::NotAuthorized => e
    render json: { status: "forbidden", message: e.message }, status: :forbidden
  end

  private

  # [line, serial unit]: the line chosen on screen, or the one a scanned code
  # belongs on (an item barcode, a serial number or a lot number).
  def find_line(list)
    unit = current_organization.item_units.find_by(id: params[:unit_id]) if params[:unit_id].present?
    return [ list.lines.find_by(id: params[:line_id]), unit ] if params[:line_id].present?

    resolution = Barcodes::Resolver.call(organization: current_organization, membership: current_membership, value: params[:code])
    if resolution.kind == :unit
      unit = resolution.record
      return [ open_line(list.lines.where(item: unit.item), prefer_location: unit.location_id), unit ]
    end
    return [ open_line(list.lines.where(item: resolution.item)), nil ] if resolution.item

    lot = Lot.where(organization: current_organization, item_id: list.lines.select(:item_id)).find_by("lower(number) = ?", params[:code].to_s.strip.downcase)
    return [ nil, nil ] unless lot
    @unknown = "Lot #{lot.number} isn't on this pick list. Choose it on the #{lot.item.name} line."
    [ open_line(list.lines.where(lot:)), nil ]
  end

  def open_line(lines, prefer_location: nil)
    candidates = lines.order(:position, :id).to_a
    candidates.find { |l| !l.done? && l.location_id == prefer_location } || candidates.find { |l| !l.done? } || candidates.first
  end

  def line_html(list, line)
    render_to_string(partial: "pick_lists/line", formats: [ :html ],
                     locals: { line:, list:, picking: list.ready? || list.picking?, available: helpers.pick_line_available(line) })
  end
end
