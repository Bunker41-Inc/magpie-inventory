require "test_helper"

class BarcodesTest < ActiveSupport::TestCase
  test "every Code 128 symbol is 11 modules wide and the stop is 13" do
    assert_equal 106, Barcodes::Code128::PATTERNS.size
    Barcodes::Code128::PATTERNS.each_with_index { |p, i| assert_equal 11, p.chars.sum(&:to_i), "pattern #{i}" }
    assert_equal 13, Barcodes::Code128::STOP.chars.sum(&:to_i)
    assert_equal 106, Barcodes::Code128::PATTERNS.uniq.size
  end

  test "Code 128 checksum (known vectors)" do
    # "PJJ123C" in code set B → checksum 54 (worked example from the GS1/ISO spec literature)
    values = Barcodes::Code128.values("PJJ123C")
    assert_equal 104, values.first
    assert_equal (104 + [ 48, 42, 42, 17, 18, 19, 35 ].each_with_index.sum { |v, i| v * (i + 1) }) % 103, values.last
    # Even-length digits use code set C
    assert_equal [ 105, 12, 34, 56 ], Barcodes::Code128.values("123456").first(4)
  end

  test "Code 128 rejects non-printable input" do
    assert_raises(Barcodes::Code128::InvalidInput) { Barcodes::Code128.values("") }
    assert_raises(Barcodes::Code128::InvalidInput) { Barcodes::Code128.values("café") }
  end

  test "GTIN normalization makes UPC-A and EAN-13 equivalent and validates check digits" do
    assert_equal "00012345678905", Barcodes::Normalizer.lookup_value("012345678905")
    assert_equal "00012345678905", Barcodes::Normalizer.lookup_value("0012345678905")
    assert_equal "012345678906", Barcodes::Normalizer.lookup_value("012345678906"), "bad check digit is matched literally"
    assert_equal "ABC-1", Barcodes::Normalizer.lookup_value("  ABC-1\r\n")
  end

  test "UPC-E expands to UPC-A" do
    assert_equal "012345000058", Barcodes::Normalizer.upc_e_to_upc_a("01234558")
    assert_includes Barcodes::Normalizer.lookup_candidates("01234558"), "00012345000058"
  end

  test "label PDFs render for every template and both code types" do
    entries = [ Labels::Sheet::Entry.new(code: "I0ABCDEFGH", title: "Cordless drill 18V with a long name that wraps", subtitle: "SKU-1", extra: "Shop") ] * 3
    Labels::Template.all.each do |template|
      %w[qr code128].each do |symbology|
        pdf = Labels::Sheet.new(entries:, template:, symbology:, base_url: "https://app.example.com", start_position: 2).render
        assert pdf.start_with?("%PDF"), "#{template.key}/#{symbology}"
      end
    end
  end
end

class PdfUnicodeTest < ActiveSupport::TestCase
  test "PDFs render non-Latin item names and symbols" do
    org, _, owner = setup_org
    loc = create_location(org, name: "倉庫 A")
    item = create_item(org, name: "Gants de sécurité ☐ — Ölfilter 日本")
    stock!(item, loc, 2, actor: owner)
    po = org.purchase_orders.create!(vendor: org.vendors.create!(name: "Fournisseur ✓"), vendor_notes: "Livraison ☐ — 日本")
    po.lines.create!(organization: org, item:, quantity_ordered: 1, unit_cost: 12.5)
    assert Purchasing::Pdf.render(po).start_with?("%PDF")
    entries = [ Labels::Sheet::Entry.new(code: item.code, title: item.name, subtitle: "€12,50", extra: loc.name) ]
    assert Labels::Sheet.new(entries:, template: Labels::Template.find("avery_5160"), base_url: "https://x.example").render.start_with?("%PDF")
  end
end
