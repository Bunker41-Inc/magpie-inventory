require "test_helper"
require "zip"

# Export everything (Reports::Archive): one ZIP with the workbook, every table of the organization's data and every
# file uploaded to it; nothing from another organization, and no secrets.
class ArchiveTest < ActiveSupport::TestCase
  # Every table with an organization_id that the ZIP has a CSV for. A new table fails this until it's added here (the
  # organization's data) or to Reports::Archive::SKIPPED_TABLES (not data, or a secret).
  EXPORTED = %w[adjustment_requests alerts audit_events categories checkout_returns checkouts comments count_templates
                custom_field_definitions folders imports invitations item_barcodes item_groups item_packs item_tags
                item_units items jobs kit_lines kits locations lots membership_locations memberships people
                pick_list_line_units pick_list_lines pick_lists purchase_order_lines purchase_orders receipt_lines
                receipts reorder_levels reservations roles sales_imports saved_reports stock_count_assignments
                stock_count_entries stock_count_lines stock_count_unknown_scans stock_counts stock_levels
                stock_movements stock_transactions support_grants support_sessions tags units vendors
                webhook_endpoints].freeze

  setup do
    @org, @owner, = setup_org(name: "Acme Hardware")
    @shop = create_location(@org, name: "Shop")
    @drill = create_item(@org, name: "Drill", cost: 120)
    stock!(@drill, @shop, 5)
    @drill.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "drill.png", content_type: "image/png")
    @org.comments.create!(commentable: @drill, user: @owner, body: "=HYPERLINK(\"http://x\") check the shelf")
    @org.webhook_endpoints.create!(url: "https://example.com/hook", events: [ WebhookEndpoint::EVENTS.keys.first ])

    @other, = setup_org(name: "Other Co")
    create_item(@other, name: "Someone else's saw")
  end

  test "every table of the organization's data is exported, or deliberately left out" do
    assert_equal EXPORTED, Reports::Archive.tables
  end

  test "the workbook, every table, every file and a README, from this organization only" do
    entries = archive
    assert_includes entries.keys, "README.txt"
    assert_includes entries.keys, "inventory.xlsx"
    EXPORTED.each { |table| assert_includes entries.keys, "data/#{table}.csv" }

    items = CSV.parse(entries["data/items.csv"], headers: true)
    assert_equal [ "Drill" ], items.map { |row| row["name"] }
    assert_no_match "Someone else's saw", entries.values.join

    assert_equal [ "Acme Hardware" ], CSV.parse(entries["data/organization.csv"], headers: true).map { |row| row["name"] }
    members = CSV.parse(entries["data/members.csv"], headers: true)
    assert_equal [ @owner.email ], members.map { |row| row["email"] }

    photo = entries.keys.grep(%r{\Afiles/items/#{@drill.id}-photos-\d+-drill\.png\z})
    assert_equal 1, photo.size
    assert_equal File.binread(Rails.root.join("public/icon.png")), entries[photo.first]
  end

  test "no secrets, and text that would run as a spreadsheet formula is neutralized" do
    entries = archive
    assert_not entries.key?("data/api_tokens.csv")
    assert_not_includes CSV.parse_line(entries["data/webhook_endpoints.csv"]), "secret"
    assert_not_includes CSV.parse_line(entries["data/invitations.csv"]), "token_digest"
    assert_not_includes CSV.parse_line(entries["data/organization.csv"]), "stripe_customer_id"
    assert_equal "'=HYPERLINK(\"http://x\") check the shelf", CSV.parse(entries["data/comments.csv"], headers: true).first["body"]
  end

  test "only for people who can see every place and costs" do
    assert Reports::Archive.available_to?(@org.memberships.first)
    assert Reports::Archive.available_to?(add_member(@org, nil, "admin"))
    assert_not Reports::Archive.available_to?(add_member(@org, nil, "manager", locations: [ @shop ]))
    no_costs = @org.roles.create!(name: "Exporter", permissions: %w[data.export])
    assert_not Reports::Archive.available_to?(add_member(@org, nil, no_costs.key))
  end

  private

  def archive
    file = Tempfile.new([ "archive", ".zip" ], binmode: true)
    Reports::Archive.new(@org).write(file.path)
    Zip::File.open(file.path) { |zip| zip.entries.reject(&:directory?).to_h { |entry| [ entry.name, entry.get_input_stream.read ] } }
  ensure
    file&.close!
  end
end
