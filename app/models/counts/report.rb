require "csv"

module Counts
  # CSV and printable PDF for a count. While counting, the PDF is a count
  # sheet with blank columns to write on; after review it's a variance report.
  module Report
    module_function

    def csv(count, analysis, show_expected:)
      CSV.generate do |csv|
        header = [ "Location", "Item", "SKU", "Lot", "Counted", "Counted by", "Counted at" ]
        header.insert(4, "Expected at start") if show_expected
        header += [ "Difference", "Decision" ] if show_expected
        csv << header
        analysis.rows.each do |row|
          line = row.line
          values = [ line.location.path_name, line.item.name, line.item.sku, line.lot&.number,
                     line.counted_quantity&.to_s("F"), line.last_counted_by&.name, line.counted_at&.iso8601 ]
          values.insert(4, row.book_at_count.to_s("F")) if show_expected
          values += [ (row.counted? ? row.variance.to_s("F") : nil), line.resolution ] if show_expected
          csv << values.map { |v| sanitize(v) }
        end
      end
    end

    # Neutralize spreadsheet formula injection (=, +, -, @ at cell start).
    def sanitize(value)
      return value unless value.is_a?(String) && value.match?(/\A[=+\-@\t\r]/) && !value.match?(/\A-?\d+(\.\d+)?\z/)
      "'#{value}"
    end

    def pdf(count, analysis, show_expected:)
      sheet = count.in_progress? || count.draft?
      PdfDocument.new(page_size: "LETTER", margin: 36, info: { Title: "#{count.reference} #{count.name}", Producer: Brand.name }).tap do |pdf|
        pdf.font_size 9
        PdfDocument.header(pdf, organization: count.organization) do
          pdf.text "#{count.name}", size: 16, style: :bold
          pdf.text "#{count.reference} · #{count.scope_description} · #{count.status_label}", color: "666666"
          pdf.text "Started #{count.started_at&.in_time_zone(count.organization.zone)&.strftime('%b %-d, %Y %-l:%M %p')}", color: "666666" if count.started_at
        end
        pdf.move_down 12

        header = [ "Location", "Item", "SKU", "Lot" ]
        header << "Expected" if show_expected && !count.blind?
        header << "Counted"
        header << "Diff." if show_expected && !sheet
        rows = analysis.rows.map do |row|
          line = row.line
          values = [ line.location.path_name, line.item.name, line.item.sku.to_s, line.lot&.number.to_s ]
          values << Quantity.format(row.book_at_count, line.item, unit: false) if show_expected && !count.blind?
          values << (sheet ? "" : (line.counted_quantity ? Quantity.format(line.counted_quantity, line.item, unit: false) : "—"))
          values << (row.counted? ? Quantity.format(row.variance, line.item, unit: false) : "") if show_expected && !sheet
          values
        end
        pdf.table([ header ] + rows, header: true, width: pdf.bounds.width, cell_style: { borders: [ :bottom ], border_color: "DDDDDD", padding: [ 5, 4 ] }) do |t|
          t.row(0).font_style = :bold
          t.row(0).background_color = "F2F2F4"
        end
        pdf.number_pages "Page <page> of <total>", at: [ pdf.bounds.right - 100, 0 ], width: 100, align: :right, size: 8
      end.render
    end
  end
end
