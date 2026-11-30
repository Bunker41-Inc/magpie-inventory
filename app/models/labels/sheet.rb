module Labels
  # Renders printable labels to PDF. Each label shows a QR code (encoding the
  # short label URL /s/<code>, which phones open directly) or a Code 128
  # barcode (the bare code, for handheld scanners), plus the name and code.
  class Sheet
    Entry = Data.define(:code, :title, :subtitle, :extra)

    SYMBOLOGIES = { "qr" => "QR code", "code128" => "Barcode (Code 128)" }.freeze

    def initialize(entries:, template:, symbology: "qr", base_url:, start_position: 1)
      @entries, @template = entries, template
      @symbology = SYMBOLOGIES.key?(symbology) ? symbology : "qr"
      @base_url = base_url.to_s.chomp("/")
      @offset = [ start_position.to_i - 1, 0 ].max % template.per_page
    end

    def render
      pdf = PdfDocument.new(page_size: @template.page_size, margin: 0, info: { Title: "Labels", Producer: Brand.name })
      @entries.each_with_index do |entry, i|
        index = i + @offset
        pdf.start_new_page if index.positive? && (index % @template.per_page).zero?
        x, y_from_top = @template.position(index)
        draw_label(pdf, entry, x, pdf.bounds.top - y_from_top)
      end
      pdf.render
    end

    private

    def draw_label(pdf, entry, x, top)
      w, h = @template.label_width, @template.label_height
      pad = [ [ h * 0.08, 3 ].max, 8 ].min
      pdf.bounding_box([ x + pad, top - pad ], width: w - 2 * pad, height: h - 2 * pad) do
        @symbology == "qr" ? draw_qr_layout(pdf, entry) : draw_barcode_layout(pdf, entry)
      end
    end

    def draw_qr_layout(pdf, entry)
      box = pdf.bounds
      size = [ box.height, box.width * 0.42 ].min
      draw_qr(pdf, "#{@base_url}/s/#{entry.code}", 0, box.top, size)
      text_x = size + 6
      pdf.bounding_box([ text_x, box.top ], width: box.width - text_x, height: box.height) do
        fit_text(pdf, entry, pdf.bounds.height)
      end
    end

    def draw_barcode_layout(pdf, entry)
      box = pdf.bounds
      text_height = [ box.height * 0.42, 34 ].min
      bar_height = box.height - text_height
      draw_code128(pdf, entry.code, 0, box.top, box.width, bar_height)
      pdf.bounding_box([ 0, box.top - bar_height - 2 ], width: box.width, height: text_height - 2) do
        fit_text(pdf, entry, pdf.bounds.height, align: :center)
      end
    end

    def fit_text(pdf, entry, height, align: :left)
      base = [ [ height / 3.4, 5 ].max, 11 ].min
      pdf.text_box entry.title.to_s, at: [ 0, pdf.bounds.top ], width: pdf.bounds.width, height: base * 2.3,
                   size: base, style: :bold, overflow: :shrink_to_fit, min_font_size: 4, align:, leading: 0
      details = [ entry.code, entry.subtitle, entry.extra ].compact_blank.join("\n")
      pdf.text_box details, at: [ 0, pdf.bounds.top - base * 2.4 ], width: pdf.bounds.width, height: height - base * 2.4,
                   size: base * 0.8, overflow: :shrink_to_fit, min_font_size: 4, align:, color: "333333"
    end

    def draw_qr(pdf, text, x, top, size)
      modules = Barcodes::Qr.matrix(text)
      n = modules.size + 2 # 1-module quiet zone each side
      cell = size / n.to_f
      pdf.fill_color "000000"
      modules.each_with_index do |row, r|
        row.each_with_index do |dark, c|
          pdf.fill_rectangle([ x + (c + 1) * cell, top - (r + 1) * cell ], cell + 0.01, cell + 0.01) if dark
        end
      end
    end

    def draw_code128(pdf, text, x, top, width, height)
      modules = Barcodes::Code128.module_count(text)
      unit = width / modules.to_f
      pdf.fill_color "000000"
      Barcodes::Code128.bars(text).each { |bx, bw| pdf.fill_rectangle([ x + bx * unit, top ], bw * unit, height) }
    end
  end
end
