module Labels
  # What a Bluetooth label printer prints (ADR-063): each label as data, not a PDF, so the page can draw it at the
  # printer's own resolution and send it as dots. The same layout as Labels::Sheet: a QR code with the name and code
  # beside it, or a Code 128 barcode with them underneath. Sizes are in millimetres.
  class Drawing
    PT_MM = 25.4 / 72

    def initialize(entries:, template:, symbology: "qr", base_url:)
      @entries, @template = entries, template
      @symbology = Sheet::SYMBOLOGIES.key?(symbology) ? symbology : "qr"
      @base_url = base_url.to_s.chomp("/")
    end

    def as_json(*)
      {
        width_mm: (@template.label_width * PT_MM).round(2),
        height_mm: (@template.label_height * PT_MM).round(2),
        symbology: @symbology,
        labels: @entries.map { |entry| label(entry) }
      }
    end

    private

    def label(entry)
      lines = { title: entry.title.to_s, details: [ entry.code, entry.subtitle, entry.extra ].compact_blank.map(&:to_s) }
      if @symbology == "qr"
        # Rows of 0 and 1, dark = 1, without the quiet zone (the drawing adds it).
        lines.merge(qr: Barcodes::Qr.matrix("#{@base_url}/s/#{entry.code}").map { |row| row.map { |dark| dark ? "1" : "0" }.join })
      else
        lines.merge(bars: Barcodes::Code128.bars(entry.code), modules: Barcodes::Code128.module_count(entry.code))
      end
    end
  end
end
