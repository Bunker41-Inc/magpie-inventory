module Picking
  module Sheet
    module_function

    def render(list)
      PdfDocument.new(page_size: "LETTER", margin: 40, info: { Title: list.reference, Producer: Brand.name }).tap do |pdf|
        pdf.font_size 10
        meta = [ list.status_label, list.job_reference.presence && "Job: #{list.job_reference}", list.destination.presence && "For: #{list.destination}",
                 list.assigned_to && "Picker: #{list.assigned_to.name}", list.due_on && "Due #{list.due_on.to_fs(:long)}" ].compact
        PdfDocument.header(pdf, organization: list.organization) do
          pdf.text "#{list.reference} · #{list.name}", size: 15, style: :bold
          pdf.text meta.join(" · "), color: "666666"
        end
        pdf.move_down 12
        rows = list.lines.includes(:item, :location, :lot, picked_units: :item_unit).sort_by { |l| [ l.location.path_name, l.item.name, l.position, l.id ] }.map do |l|
          [ "☐", l.location.path_name, item_text(l), l.item.sku.to_s, Quantity.format(l.quantity_requested, l.item), l.quantity_picked.positive? ? Quantity.format(l.quantity_picked, l.item, unit: false) : "" ]
        end
        pdf.table([ [ "", "Location", "Item", "SKU", "Requested", "Picked" ] ] + rows, header: true, width: pdf.bounds.width,
                  cell_style: { borders: [ :bottom ], border_color: "DDDDDD", padding: [ 6, 4 ] }) do |t|
          t.row(0).font_style = :bold
          t.row(0).background_color = "F2F2F4"
        end
      end.render
    end

    # The lot to take, or the serial numbers picked (blank lines to write them on).
    def item_text(line)
      if line.lot
        "#{line.item.name}\nLot #{line.lot.label}"
      elsif line.item.serialized?
        serials = line.picked_units.map { |pick| pick.item_unit.serial_number }
        "#{line.item.name}\nS/N: #{serials.any? ? serials.join(', ') : '_' * 24}"
      else
        line.item.name
      end
    end
  end
end
