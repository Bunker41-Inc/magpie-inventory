require "test_helper"

# A page for each city people search with (ADR-089): what's true there, how help works from Sault Ste. Marie, and the
# city named for search engines and AI assistants.
class CityPagesTest < ActionDispatch::IntegrationTest
  teardown { %w[LEGAL_DATA_LOCATION BETA PUBLIC_SITE].each { |key| ENV.delete(key) } }

  test "each city's page is titled for search, says where it's made and links the business pages that fit" do
    Marketing::CITIES.each do |city|
      get city_page_path(city.slug)
      assert_response :success, city.slug
      assert_select "title", "#{city.search_title} · #{Brand.name}"
      assert_select "meta[name=description][content=?]", city.search_description
      assert_select "h1", city.headline
      assert_select "main", text: /Made in Sault Ste\. Marie, Ontario/
      city.local.each { |_icon, title, _body| assert_select "main h3", title }
      city.industries.each do |slug, line|
        assert Marketing.find(slug), "#{city.slug} names a business page that doesn't exist: #{slug}"
        assert_select "main a[href=?]", industry_page_path(slug), text: /#{Regexp.escape(line)}/
      end
      (Marketing::CITIES - [ city ]).each { |other| assert_select "main a[href=?]", city_page_path(other.slug) }
      assert_select "a[href=?]", new_user_registration_path, minimum: 1
      assert_operator city.search_title.length, :<=, 60, city.slug
      assert_operator city.search_description.length, :<=, 170, city.slug
    end
  end

  test "each page says something of its own, not the same page with the city's name swapped" do
    pages = Marketing::CITIES.map { |city| [ city.headline, city.lede, city.local_heading, *city.local.map(&:second), *city.faq.map(&:first) ] }
    pages.combination(2).each { |one, other| assert_empty one & other }
  end

  test "only Sault Ste. Marie offers help in person; the others say help is by email" do
    get city_page_path("sault-ste-marie")
    assert_select "h2", "We'll come to you"
    assert_select "a[href^='mailto:#{Brand.support_email}'][href*='subject=A%20visit%20in%20Sault%20Ste.%20Marie']", "Ask for a visit"
    assert_select "summary", "Can someone help us set it up in person?"

    assert_equal [ "sault-ste-marie" ], Marketing::CITIES.select(&:visit).map(&:slug)
    Marketing::CITIES.reject(&:visit).map(&:slug).each do |slug|
      get city_page_path(slug)
      assert_select "h2", text: "We'll come to you", count: 0
      assert_select "a", text: "Ask for a visit", count: 0
      assert_no_match(/in person|come to you|on site/i, response.body, slug)
      assert_select "main p", text: /Help is by email, from Bunker41 in Sault Ste\. Marie/
    end
  end

  test "where the data is stored is said only when the Privacy Policy says it" do
    get city_page_path("toronto")
    assert_no_match "Data stored in", response.body
    assert_select "summary", text: "Where is our data stored?", count: 0

    ENV["LEGAL_DATA_LOCATION"] = "Canada"
    get city_page_path("toronto")
    assert_select "main li", text: /Data stored in Canada/, minimum: 1
    assert_select "summary", "Where is our data stored?"
  end

  test "search engines and AI assistants are told the city beyond doubt, who offers it, and its questions" do
    ENV["BETA"] = "1"
    city = Marketing.city("sault-ste-marie")
    get city_page_path(city.slug)
    graph = css_select("script[type='application/ld+json']").map { |script| JSON.parse(script.text) }.filter_map { |block| block["@graph"] }.flatten.index_by { |node| node["@type"] }

    service = graph.fetch("Service")
    assert_equal city_page_url(city.slug), service["url"]
    assert_equal "City", service.dig("areaServed", "@type")
    assert_equal "Sault Ste. Marie", service.dig("areaServed", "name")
    assert_equal "https://en.wikipedia.org/wiki/Sault_Ste._Marie,_Ontario", service.dig("areaServed", "sameAs")
    assert_equal "Ontario", service.dig("areaServed", "containedInPlace", "name")
    assert_equal Brand.legal_entity, service.dig("provider", "name")
    assert_equal({ "@type" => "PostalAddress", "addressLocality" => "Sault Ste. Marie", "addressRegion" => "Ontario", "addressCountry" => "CA" },
                 service.dig("provider", "address"))
    assert_equal "0", service.dig("offers", "price")
    assert_equal Marketing.city_faq(city).map(&:first), graph.fetch("FAQPage")["mainEntity"].pluck("name")

    ENV.delete("BETA")
    get city_page_path(city.slug)
    assert_no_match "Free during the beta", css_select("script[type='application/ld+json']").text
  end

  test "the home page says where its maker is" do
    get root_path
    organization = JSON.parse(css_select("script[type='application/ld+json']").first.text)["@graph"].find { |node| node["@type"] == "Organization" }
    assert_equal "Sault Ste. Marie", organization.dig("address", "addressLocality")
  end

  test "every public page's footer links the cities; the sitemap and llms.txt list them" do
    get features_path
    Marketing::CITIES.each { |city| assert_select "footer a[href=?]", city_page_path(city.slug), city.name }

    get sitemap_path
    Marketing::CITIES.each { |city| assert_includes response.body, "<loc>#{city_page_url(city.slug)}</loc>" }

    get "/llms.txt"
    assert_includes response.body, "Made by #{Brand.legal_entity} (#{Brand.maker_url}) in Sault Ste. Marie, Ontario, Canada."
    assert_includes response.body, "## In Ontario"
    Marketing::CITIES.each { |city| assert_includes response.body, "[#{city.search_title}](#{city_page_url(city.slug)}): #{city.search_description}" }
  end

  test "an unknown city isn't found, and without the public site there are no city pages" do
    get "/inventory-software/atlantis"
    assert_response :not_found

    ENV["PUBLIC_SITE"] = "0"
    get "/inventory-software/sudbury"
    assert_response :not_found
  end
end
