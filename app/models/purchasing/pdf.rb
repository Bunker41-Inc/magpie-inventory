module Purchasing
  module Pdf
    module_function

    def render(po, show_cost: true)
      org = po.organization
      money = ->(v) { ActiveSupport::NumberHelper.number_to_currency(v, unit: Money.symbol(po.currency)) }
      PdfDocument.new(page_size: "LETTER", margin: 48, info: { Title: po.reference, Producer: Brand.name }).tap do |pdf|
        pdf.font_size 10
        # Goes to vendors: the buyer's own logo when they've added one, never Magpie's.
        PdfDocument.header(pdf, organization: org, brand: false) do
          pdf.text org.name, size: 16, style: :bold
          pdf.text "Purchase order #{po.reference}", size: 12
          pdf.text "Status: #{po.status_label} · #{po.created_at.to_date.to_fs(:long)}", color: "666666"
        end
        pdf.move_down 14
        pdf.table([ [ "Vendor", "Ship to" ],
                    [ [ po.vendor.name, po.vendor.contact_name, po.vendor.email, po.vendor.phone, po.vendor.address ].compact_blank.join("\n"),
                      [ po.ship_to_location&.name, po.ship_to_location&.address ].compact_blank.join("\n").presence || "—" ] ],
                  width: pdf.bounds.width, cell_style: { borders: [], padding: [ 2, 0 ] }) { |t| t.row(0).font_style = :bold }
        if po.expected_on
          pdf.move_down 6
          pdf.text "Expected: #{po.expected_on.to_fs(:long)}"
        end
        pdf.move_down 14
        header = [ "Item", "Vendor SKU", "Qty" ]
        header += [ "Unit cost", "Total" ] if show_cost
        rows = po.lines.includes(:item).map do |l|
          row = [ l.item.name, l.vendor_sku.presence || l.item.vendor_sku.to_s, Quantity.format(l.quantity_ordered, l.item) + (l.units_per_package == 1 ? "" : " (× #{Quantity.format(l.units_per_package)})") ]
          row += [ money.(l.unit_cost), money.(l.line_total) ] if show_cost
          row
        end
        pdf.table([ header ] + rows, header: true, width: pdf.bounds.width, cell_style: { borders: [ :bottom ], border_color: "DDDDDD", padding: [ 5, 4 ] }) do |t|
          t.row(0).font_style = :bold
          t.row(0).background_color = "F2F2F4"
        end
        if show_cost
          pdf.move_down 10
          [ [ "Subtotal", po.subtotal ], [ "Tax", po.tax ], [ "Shipping", po.shipping ], [ "Discount", -po.discount ], [ "Total", po.total ] ].each do |label, value|
            pdf.text "#{label}: #{money.(value)}", align: :right, style: (label == "Total" ? :bold : :normal)
          end
        end
        if po.vendor_notes.present?
          pdf.move_down 14
          pdf.text "Notes", style: :bold
          pdf.text po.vendor_notes
        end
      end.render
    end
  end
end
