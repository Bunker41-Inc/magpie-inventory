require "test_helper"

# Pages for what people search before they know a product's name (ADR-092): the inventory count app, Canada, the count
# sheet guide, and the home page titled with the words people search for.
class SearchPagesTest < ActionDispatch::IntegrationTest
  teardown { %w[LEGAL_DATA_LOCATION BETA].each { |key| ENV.delete(key) } }

  test "the home page is titled with what people search for" do
    get root_path
    assert_select "title", "Open source inventory management software · #{Brand.name}"
    assert_select "meta[name=description][content^=?]", "Open source inventory management software for teams"
    assert_select "footer a[href=?]", count_app_path, text: "Inventory count app"
    assert_select "footer a[href=?]", canada_page_path, text: "Inventory software in Canada"
  end

  test "the inventory count app page: titled for search, each part of counting, guides, and its questions" do
    page = Marketing::COUNT_APP
    get count_app_path
    assert_response :success
    assert_select "title", "#{page.search_title} · #{Brand.name}"
    assert_select "meta[name=description][content=?]", page.search_description
    assert_operator page.search_title.length, :<=, 60
    assert_operator page.search_description.length, :<=, 170
    assert_select "h1", page.headline
    page.sections.each { |section| assert_select "main h2", section.title }
    %w[how-to-do-a-stock-count inventory-count-sheet cycle-counting blind-counts].each { |slug| assert_select "main a[href=?]", learn_article_path(slug) }
    assert_select "main a[href=?]", help_article_path("counting")
    Marketing.count_app_faq.each { |question, _| assert_select "summary", question }
    data = structured_data
    assert_equal Marketing.count_app_faq.map(&:first), data.find { |node| node["@type"] == "FAQPage" }["mainEntity"].map { |q| q["name"] }
    assert data.any? { |node| node["@type"] == "SoftwareApplication" }
  end

  test "Canada's page: made in Sault Ste. Marie, every city page and kind of business, help in person only in the Soo" do
    get canada_page_path
    assert_response :success
    assert_select "title", "Inventory management software made in Canada · #{Brand.name}"
    assert_select "h1", "Inventory software made in Canada."
    assert_select "main", text: /Made in Sault Ste\. Marie, Ontario/
    Marketing::CITIES.each { |city| assert_select "main a[href=?]", city_page_path(city.slug) }
    Marketing::INDUSTRIES.each { |industry| assert_select "main a[href=?]", industry_page_path(industry.slug) }
    assert_select "summary", "Can someone help us set up in person?"
    assert_match "In Sault Ste. Marie, yes", response.body
    assert_no_match(/come to your|on site|visit you/i, response.body.sub("come to you. Everywhere else", ""))
    service = structured_data.find { |node| node["@type"] == "Service" }
    assert_equal({ "@type" => "Country", "name" => "Canada", "sameAs" => "https://en.wikipedia.org/wiki/Canada" }, service["areaServed"])
  end

  test "Canada's page says where the data is stored only when the Privacy Policy says it" do
    get canada_page_path
    assert_no_match "stored in", response.body
    assert_select "summary", text: "Where is our data stored?", count: 0

    ENV["LEGAL_DATA_LOCATION"] = "Canada"
    get canada_page_path
    assert_select "meta[name=description][content*=?]", "with your data stored in Canada"
    assert_select "main h3", "Your data stored in Canada"
    assert_select "summary", "Where is our data stored?"
  end

  test "the count sheet guide links a template that downloads, with an empty Counted column" do
    get learn_article_path("inventory-count-sheet")
    assert_response :success
    assert_select "main a[href='/templates/inventory-count-sheet.csv']"
    rows = CSV.read(Rails.public_path.join("templates/inventory-count-sheet.csv"))
    assert_equal [ "Place", "Item", "SKU or barcode", "Unit", "Counted", "Counted by", "Notes" ], rows.first
    assert rows.drop(1).all? { |row| row[4].nil? }, "the Counted column is left empty"
    get learn_article_path("how-to-do-a-stock-count")
    assert_select "main a[href=?]", learn_article_path("inventory-count-sheet")
  end

  test "both pages are in the sitemap and llms.txt" do
    get sitemap_path
    [ count_app_url, canada_page_url ].each { |url| assert_includes response.body, "<loc>#{url}</loc>" }
    get llms_path
    assert_includes response.body, "](#{count_app_url}): #{Marketing::COUNT_APP.search_description}"
    assert_includes response.body, "[Inventory software made in Canada](#{canada_page_url})"
  end

  private

  def structured_data
    css_select("script[type='application/ld+json']").flat_map { |script| JSON.parse(script.text).then { |data| data["@graph"] || [ data ] } }
  end
end
