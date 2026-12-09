require "test_helper"

# Search finds an item by any number on it and forgives a misspelling (ADR-073).
class ItemSearchTest < ActiveSupport::TestCase
  setup do
    @org, = setup_org
    @oem = @org.custom_field_definitions.create!(name: "OEM number", field_type: "text")
    @spin_on = create_item(@org, name: "Oil filter, bypass spin-on (LF-11355)", sku: "OF-200", vendor_sku: "FL-9001",
                                 part_numbers: [ "LF-11355", "P-554004" ], custom_fields: { @oem.key => "7039593" })
    @cartridge = create_item(@org, name: "Oil filter cartridge", sku: "OF-210")
    @hose = create_item(@org, name: "Hydraulic hose assembly 1/2 in x 36 in", sku: "HY-36", part_numbers: [ "HD-100391" ])
    @bearing = create_item(@org, name: "Bearing 6203-2RS", sku: "BRG-6203")
    @wrench = create_item(@org, name: "Torque wrench 1/2 in drive", sku: "TW-12")
  end

  def search(query, scope = @org.items.active) = Items::Search.new(scope, query)

  # Sorted here, not by the database: how Postgres orders "Oil filter, bypass" against "Oil filter cartridge" depends on
  # the server's collation (Linux skips the comma, macOS doesn't).
  def found(query) = search(query).results.map(&:name).sort

  test "finds an item by a custom field's value, its other part numbers and its vendor's number" do
    assert_equal [ @spin_on.name ], found("7039593")
    assert_equal [ @spin_on.name ], found("P-554004")
    assert_equal [ @spin_on.name ], found("fl-9001")
    assert_equal [ @hose.name ], found("HD-100391")
  end

  test "a part number is found with or without its dash or spaces, or by part of it" do
    assert_equal [ @spin_on.name ], found("lf11355")
    assert_equal [ @spin_on.name ], found("LF 11355")
    assert_equal [ @hose.name ], found("hd100391")
    assert_equal [ @spin_on.name ], found("1355")
  end

  test "every word typed starts a word of the item, in any order" do
    assert_equal [ @cartridge.name, @spin_on.name ], found("filter oil")
    assert_equal [ @hose.name ], found("hyd hose 36")
  end

  test "a misspelt word is corrected to a word the business's items use, and said so" do
    s = search("oil filtr")
    assert_equal "oil filter", s.corrected_query
    assert_equal 2, s.count
    assert_equal [ @cartridge, @spin_on ].map(&:id).sort, s.results.map(&:id).sort
    assert_equal "hydraulic", search("hydrolic").corrected_query
    assert_equal "torque wrench", search("torqe wrench").corrected_query
    assert_equal "bearing", search("bering").corrected_query
  end

  test "an exact match is never corrected, and a number is never changed" do
    assert_nil search("oil filter").corrected_query
    assert_nil search("6204").corrected_query
    assert_equal 0, search("6204").count
  end

  test "corrections come only from this business's own items" do
    other, = setup_org
    create_item(other, name: "Gasket sealant")
    assert_nil search("gaskit").corrected_query
    assert_equal 0, search("gaskit").count
  end

  test "with nothing found even corrected, the nearest names are suggested" do
    s = search("Baering 6203 2RZ")
    assert_equal 0, s.count
    assert_equal [ @bearing ], s.suggestions
    assert_empty search("zzqx").suggestions
    assert_empty search("oil filter").suggestions, "only when nothing matches"
  end

  test "the best first: the name, SKU or code as typed, then names starting with it" do
    lamp = create_item(@org, name: "Oil filter")
    ranked = search("oil filter").ranked.to_a
    assert_equal lamp, ranked.first
    # Both start with it; between them, name order (which depends on the server's collation).
    assert_equal [ @cartridge, @spin_on ].sort_by(&:id), ranked.drop(1).sort_by(&:id)
    assert_equal @hose, search("hy-36").ranked.first
  end

  test "a barcode, a label code or a serial number finds its item exactly" do
    @hose.item_barcodes.create!(organization: @org, value: "0123456789012")
    assert_equal [ @hose.name ], found("0123456789012")
    assert_equal [ @wrench.name ], found(@wrench.code)
  end

  test "a single letter doesn't match nearly everything" do
    assert_operator search("o").count, :<, 3
  end

  test "Item.search stays exact, for the API" do
    assert_empty @org.items.search("oil filtr")
    assert_equal [ @spin_on ], @org.items.search("7039593").to_a
  end

  # The 30,000-item demo answered in 20 to 60 ms (from 130 to 440) because every condition has an index (ADR-073): this
  # guards that no condition makes the database read every item, and that a search is a few queries however many match.
  test "a search of a business with thousands of items uses its indexes and a few queries" do
    now = Time.current
    nouns = %w[filter hose bearing wrench gasket clamp fitting valve seal belt nozzle pump coupling bushing washer bolt nut screw spring pin]
    kinds = %w[hydraulic steel brass rubber nylon heavy light spin-on inline threaded flanged sealed greased stainless copper]
    Item.insert_all!((1..20_000).map do |n|
      { organization_id: @org.id, number: 1000 + n, code: "T#{n.to_s.rjust(6, '0')}", name: "#{kinds[n % 15].capitalize} #{nouns[(n / 15) % 20]} #{n}",
        sku: "SK-#{n}", part_numbers: [ "PN-#{n * 7}" ], created_at: now, updated_at: now }
    end)
    Item.connection.execute("ANALYZE items")

    explained = Item.transaction do
      Item.connection.execute("SET LOCAL enable_seqscan = off")
      Item.connection.execute("SET LOCAL pg_trgm.word_similarity_threshold = #{Items::Search::NEAREST}")
      [ Items::Search.exact(@org.items.active, "valve 1355").to_sql, @org.items.active.where("? <% items.search_text", "baering").to_sql ]
        .map { |sql| Item.connection.select_values("EXPLAIN #{sql}").join("\n") }
    end
    assert_no_match(/Seq Scan on items|SubPlan/, explained.first)
    assert_match(/BitmapOr.*index_items_on_search_vector.*index_items_on_search_text_trgm/m, explained.first)
    assert_match(/index_items_on_search_text_trgm/, explained.last)

    queries = []
    counter = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" || payload[:sql].match?(/\A(SAVEPOINT|RELEASE)/) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      s = search("brass valve")
      assert_operator s.count, :>, 30
      assert_equal 30, s.ranked.limit(30).to_a.size
    end
    assert_equal 2, queries.size, queries.join("\n")
  end
end
