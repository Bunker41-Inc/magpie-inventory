module Labels
  # Label stock definitions in PDF points (1 in = 72 pt, 1 mm = 2.8346 pt).
  # Sheet templates match common Avery layouts; thermal templates are one
  # label per page for label printers (Zebra, DYMO, Brother, Rollo…).
  Template = Data.define(:key, :name, :page_size, :label_width, :label_height, :columns, :rows, :top, :left, :column_gap, :row_gap) do
    IN = 72.0
    MM = 72.0 / 25.4

    def per_page = columns * rows
    def sheet? = per_page > 1

    def position(index)
      slot = index % per_page
      col = slot % columns
      row = slot / columns
      [ left + col * (label_width + column_gap), top + row * (label_height + row_gap) ]
    end

    def self.all
      @all ||= [
        new("avery_5160", "Address labels · 1\" × 2⅝\" · 30 per Letter sheet (Avery 5160)", "LETTER", 2.625 * IN, 1 * IN, 3, 10, 0.5 * IN, 0.1875 * IN, 0.125 * IN, 0),
        new("avery_5163", "Shipping labels · 2\" × 4\" · 10 per Letter sheet (Avery 5163)", "LETTER", 4 * IN, 2 * IN, 2, 5, 0.5 * IN, 0.156 * IN, 0.188 * IN, 0),
        new("avery_22805", "Square labels · 1.5\" × 1.5\" · 24 per Letter sheet (Avery 22805)", "LETTER", 1.5 * IN, 1.5 * IN, 4, 6, 0.75 * IN, 0.625 * IN, 0.3125 * IN, 0.2 * IN),
        new("a4_l7160", "Labels · 63.5 × 38.1 mm · 21 per A4 sheet (Avery L7160)", "A4", 63.5 * MM, 38.1 * MM, 3, 7, 15.15 * MM, 7.2 * MM, 2.5 * MM, 0),
        new("a4_l7651", "Mini labels · 38.1 × 21.2 mm · 65 per A4 sheet (Avery L7651)", "A4", 38.1 * MM, 21.2 * MM, 5, 13, 10.7 * MM, 4.7 * MM, 2.5 * MM, 0),
        new("thermal_2x1", "Label printer · 2\" × 1\"", [ 2 * IN, 1 * IN ], 2 * IN, 1 * IN, 1, 1, 0, 0, 0, 0),
        new("thermal_225x125", "Label printer · 2.25\" × 1.25\"", [ 2.25 * IN, 1.25 * IN ], 2.25 * IN, 1.25 * IN, 1, 1, 0, 0, 0, 0),
        new("thermal_4x6", "Label printer · 4\" × 6\"", [ 4 * IN, 6 * IN ], 4 * IN, 6 * IN, 1, 1, 0, 0, 0, 0),
        new("thermal_57x32", "Label printer · 57 × 32 mm", [ 57 * MM, 32 * MM ], 57 * MM, 32 * MM, 1, 1, 0, 0, 0, 0),
        # Common rolls for small Bluetooth label printers such as the Phomemo M110 (ADR-063).
        new("thermal_40x30", "Label printer · 40 × 30 mm", [ 40 * MM, 30 * MM ], 40 * MM, 30 * MM, 1, 1, 0, 0, 0, 0),
        new("thermal_50x30", "Label printer · 50 × 30 mm", [ 50 * MM, 30 * MM ], 50 * MM, 30 * MM, 1, 1, 0, 0, 0, 0)
      ]
    end

    def self.find(key) = all.find { |t| t.key == key } || all.first
  end
end
