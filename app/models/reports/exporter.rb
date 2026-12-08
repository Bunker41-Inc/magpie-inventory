require "csv"

module Reports
  # Writes a report to CSV, XLSX or PDF. Values are raw (numbers stay numbers
  # in spreadsheets); text cells are protected against formula injection.
  class Exporter
    PDF_ROW_LIMIT = 5000
    NUMERIC = %i[quantity delta money integer percent].freeze

    def initialize(report)
      @report = report
      @columns = report.visible_columns
    end

    def csv
      CSV.generate do |out|
        out << @columns.map(&:label)
        @report.each_row { |row| out << @columns.map { |c| csv_value(row[c.key], c) } }
      end
    end

    def xlsx
      package = Axlsx::Package.new
      package.use_shared_strings = true
      # Excel's sheet names can't have : \ / ? * [ ] (a view's title is "Report: View").
      package.workbook.add_worksheet(name: @report.title.tr(":\\/?*[]", " ").squeeze(" ").first(31)) do |sheet|
        bold = sheet.styles.add_style(b: true, bg_color: "F2F2F4")
        money = sheet.styles.add_style(num_fmt: 4)
        sheet.add_row(@columns.map(&:label), style: bold)
        @report.each_row do |row|
          sheet.add_row(@columns.map { |c| xlsx_value(row[c.key], c) }, style: @columns.map { |c| c.type == :money ? money : nil },
                        types: @columns.map { |c| %i[quantity delta money integer].include?(c.type) ? :float : :string })
        end
      end
      package.to_stream.read
    end

    def pdf
      rows = []
      @report.each_row { |row| rows << @columns.map { |c| display(row[c.key], c) }; break if rows.size >= PDF_ROW_LIMIT }
      PdfDocument.new(page_size: "LETTER", page_layout: @columns.size > 6 ? :landscape : :portrait, margin: 32,
                      info: { Title: @report.title, Producer: Brand.name }).tap do |pdf|
        pdf.font_size 8
        PdfDocument.header(pdf, organization: @report.organization, brand_width: 76, logo_box: [ 130, 46 ]) do
          pdf.text @report.title, size: 14, style: :bold
          pdf.text "#{@report.organization.name} · generated #{Time.current.in_time_zone(@report.organization.zone).strftime('%b %-d, %Y %-l:%M %p')}", color: "666666"
        end
        pdf.move_down 10
        if rows.empty?
          pdf.text "No data for these filters."
        else
          pdf.table([ @columns.map(&:label) ] + rows, header: true, width: pdf.bounds.width,
                    cell_style: { borders: [ :bottom ], border_color: "DDDDDD", padding: [ 4, 3 ], overflow: :shrink_to_fit }) do |t|
            t.row(0).font_style = :bold
            t.row(0).background_color = "F2F2F4"
          end
        end
        pdf.text("Showing the first #{PDF_ROW_LIMIT} rows — export CSV or Excel for everything.", color: "999999") if rows.size >= PDF_ROW_LIMIT
        pdf.number_pages "<page> / <total>", at: [ pdf.bounds.right - 60, 0 ], width: 60, align: :right, size: 7
      end.render
    end

    # On screen and in the PDF: readable dates, signed changes, thousands
    # separators, and a dash for "nothing" (spreadsheets keep raw values).
    def display(value, column)
      return "—" if value.nil? && (NUMERIC + %i[date datetime]).include?(column.type)
      case column.type
      when :money then ActiveSupport::NumberHelper.number_to_currency(value, unit: Money.symbol(@report.organization.currency))
      when :quantity then Quantity.format(value)
      when :delta then value.negative? ? "−#{Quantity.format(value.abs)}" : "#{'+' if value.positive?}#{Quantity.format(value)}"
      when :integer then ActiveSupport::NumberHelper.number_to_delimited(value)
      when :datetime then value.in_time_zone(@report.organization.zone).strftime("%b %-d, %Y %H:%M")
      when :date then value.to_date.strftime("%b %-d, %Y")
      when :percent then "#{ActiveSupport::NumberHelper.number_to_rounded(value, precision: 1, strip_insignificant_zeros: true)}%"
      else value.to_s
      end
    end

    private

    def csv_value(value, column)
      case column.type
      when :quantity, :delta, :money then value.nil? ? nil : Quantity.to_api(value)
      when :percent then value&.to_s
      when :datetime then value&.in_time_zone(@report.organization.zone)&.iso8601
      else Counts::Report.sanitize(value.is_a?(String) ? value : value&.to_s)
      end
    end

    def xlsx_value(value, column)
      case column.type
      when :quantity, :delta, :money, :integer, :percent then value&.to_f
      when :datetime then value&.in_time_zone(@report.organization.zone)&.strftime("%Y-%m-%d %H:%M")
      else Counts::Report.sanitize(value.to_s)
      end
    end
  end
end
