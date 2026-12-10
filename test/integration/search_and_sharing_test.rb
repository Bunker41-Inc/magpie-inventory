require "test_helper"

# Being found (ADR-084): the picture and words a link to a public page shows in a chat, a post or an email; what
# search engines read (titles, structured data, the sitemap); and what AI assistants read (llms.txt, the guides as
# Markdown).
class SearchAndSharingTest < ActionDispatch::IntegrationTest
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b

  test "every share card has its picture: a 1200 × 630 PNG small enough for every chat app to show" do
    Marketing.share_cards.each do |card|
      path = Rails.root.join("app/assets/images/share/#{card.key}.png")
      assert path.exist?, "#{card.key}.png is missing (bin/rails runner script/share_cards.rb)"
      header = path.binread(24)
      assert_equal PNG_SIGNATURE, header[0, 8], "#{card.key}.png isn't a PNG"
      assert_equal [ 1200, 630 ], header[16, 8].unpack("NN"), "#{card.key}.png isn't 1200 × 630"
      assert path.size < 300.kilobytes, "#{card.key}.png is #{path.size / 1024} KB; WhatsApp skips previews over 300 KB"
    end
    assert_equal Marketing.share_cards.map(&:key).uniq, Marketing.share_cards.map(&:key)
  end

  test "each card's page draws its words and its screenshot or icon, for the script to capture" do
    Marketing.share_cards.each do |card|
      get share_card_path(card.key)
      assert_response :success
      assert_select "[data-share-card='#{card.key}'] h1", text: card.title
      assert_select "[data-share-card='#{card.key}'] #{card.icon ? '.icon-tile svg' : 'figure img'}"
    end
  end

  test "every public page links to its own card, with its address, title, description and what the picture shows" do
    public_pages.each do |path, card|
      get path
      assert_response :success, path
      url = "http://www.example.com#{path}"
      assert_select "link[rel=canonical][href='#{url}']", 1, path
      assert_select "meta[property='og:url'][content='#{url}']", 1, path
      assert_select "meta[property='og:image'][content^='http://www.example.com/assets/share/#{card}-']", 1, path
      assert_select "meta[property='og:image:width'][content='1200']", 1
      assert_select "meta[property='og:image:height'][content='630']", 1
      assert_select "meta[property='og:image:alt'][content=?]", Marketing.share_card(card).alt, { count: 1 }, path
      assert_select "meta[name='twitter:card'][content=summary_large_image]", 1
      title = css_select("title").text
      assert_select "meta[property='og:title'][content=?]", title
      assert_select "meta[name='twitter:title'][content=?]", title
      description = css_select("meta[name=description]").first["content"]
      assert description.present?, "#{path} has no description"
      assert_select "meta[property='og:description'][content=?]", description
    end
  end

  test "signing up shows the public site's card, and the apps' own screens don't carry any" do
    get new_user_registration_path
    assert_select "meta[property='og:image'][content*='/assets/share/home-']"
    assert_select "meta[name=description]"

    get new_user_registration_path, headers: { "User-Agent" => "Magpie iOS/2.1 Hotwire Native iOS; Turbo Native iOS" }
    assert_select "meta[property='og:image']", 0
  end

  test "each business's page is titled with what people search for, with a description that doesn't repeat itself" do
    Marketing::INDUSTRIES.each do |industry|
      get industry_page_path(industry.slug)
      assert_select "title", "#{industry.search_title} · #{Brand.name}"
      assert_select "meta[name=description][content=?]", industry.search_description
      assert_select "h1", text: industry.headline
      assert_operator industry.search_title.length, :<=, 60, industry.slug
      assert_operator industry.search_description.length, :<=, 170, industry.slug
      sentences = industry.search_description.split(/(?<=\.)\s+/)
      assert_equal sentences.uniq, sentences, industry.slug
    end
    titles = public_pages.map { |path, _| get(path) && css_select("title").text }
    assert_equal titles.uniq, titles, "two public pages share a title"
  end

  test "every page's structured data reads, and its breadcrumbs end at the page itself" do
    public_pages.each do |path, _card|
      next if path == new_user_registration_path
      get path
      blocks = css_select("script[type='application/ld+json']").map { |script| JSON.parse(script.text) }
      next assert(blocks.first["@graph"], "the home page names the site in one graph") if path == root_path
      crumbs = blocks.find { |block| block["@type"] == "BreadcrumbList" }
      assert crumbs, "#{path} has no breadcrumbs"
      assert_equal "Home", crumbs["itemListElement"].first["name"]
      assert_equal "http://www.example.com#{path}", crumbs["itemListElement"].last["item"]
      assert_equal (1..crumbs["itemListElement"].size).to_a, crumbs["itemListElement"].pluck("position")
    end
  end

  test "the home page names the site, its maker and the product, where to get it and what it costs" do
    ENV["BETA"] = "1"
    get root_path
    graph = JSON.parse(css_select("script[type='application/ld+json']").first.text)["@graph"].index_by { |node| node["@type"] }
    assert_equal Brand.name, graph["WebSite"]["name"]
    assert_equal Brand.legal_entity, graph["Organization"]["name"]
    app = graph["SoftwareApplication"]
    assert_equal Changelog.version, app["softwareVersion"]
    assert_includes app["sameAs"], Marketing::APP_STORE_URL
    assert_includes app["operatingSystem"], "iOS"
    assert_equal "0", app.dig("offers", "price")
    assert_equal({ "@id" => graph["Organization"]["@id"] }, app["publisher"])

    ENV.delete("BETA")
    get root_path
    app = JSON.parse(css_select("script[type='application/ld+json']").first.text)["@graph"].find { |node| node["@type"] == "SoftwareApplication" }
    assert_nil app["offers"], "it's only said to be free during the beta"
  ensure
    ENV.delete("BETA")
  end

  test "a guide tells search engines it's an article, and offers itself as Markdown with full addresses" do
    guide = HelpArticle.find("counting")
    get help_article_path(guide.slug)
    article = css_select("script[type='application/ld+json']").map { |s| JSON.parse(s.text) }.find { |b| b["@type"] == "TechArticle" }
    assert_equal guide.title, article["headline"]
    assert_equal guide.summary, article["description"]
    assert_equal guide.chapter.title, article["articleSection"]
    assert_select "link[rel=alternate][type='text/markdown'][href='#{help_article_url(guide.slug, format: :md)}']"

    get help_article_path(guide.slug, format: :md)
    assert_response :success
    assert_equal "text/markdown", response.media_type
    assert response.body.start_with?("# #{guide.title}\n\n> #{guide.summary}\n\n")
    assert_match %r{!\[[^\]]+\]\(http://www\.example\.com/assets/help/counts-new-\h+\.webp\)}, response.body
    assert_includes response.body, "](http://www.example.com/help/count-schedules)"
    assert_no_match %r{\]\(/}, response.body, "a link is still relative"
    assert_no_match %r{\]\([a-z0-9-]+( "|\))}, response.body, "a screenshot is still a bare name"
  end

  test "llms.txt says what the product is and links every page, business and guide" do
    get "/llms.txt"
    assert_response :success
    assert_equal "text/plain", response.media_type
    body = response.body
    assert body.start_with?("# #{Brand.name}\n\n> #{Brand.name} is inventory software")
    [ root_url, features_url, compare_url, open_source_url, releases_url, llms_full_url, Marketing::APP_STORE_URL ].each { |url| assert_includes body, "(#{url})" }
    Marketing::INDUSTRIES.each { |industry| assert_includes body, "[#{industry.search_title}](#{industry_page_url(industry.slug)}): #{industry.search_description}" }
    HelpArticle.all.each { |guide| assert_includes body, "[#{guide.title}](#{help_article_url(guide.slug)})" }
    Marketing.faq.each { |question, _| assert_includes body, "### #{question}" }
    assert_no_match(/&amp;|&#39;/, body, "plain text, not HTML")
  end

  test "llms-full.txt has every feature and every guide in full" do
    get "/llms-full.txt"
    assert_response :success
    Marketing::FEATURE_GROUPS.each { |group, _icon, features| assert_includes response.body, "- **#{features.first.first}**:" }
    HelpArticle.all.each do |guide|
      assert_includes response.body, "Source: #{help_article_url(guide.slug)}\n\n# #{guide.title}\n"
    end
  end

  test "the sitemap lists the guides' front page and when the last version came out; without the public site there's no llms.txt" do
    get sitemap_path
    assert_includes response.body, "<loc>#{help_url}</loc>"
    assert_includes response.body, "<lastmod>#{Changelog.releases.first.date.iso8601}</lastmod>"

    ENV["PUBLIC_SITE"] = "0"
    get "/llms.txt"
    assert_response :not_found
  ensure
    ENV.delete("PUBLIC_SITE")
  end

  private

  # Each public page and the card it shows.
  def public_pages
    guides = HelpArticle.by_chapter.map { |chapter, guides| [ help_article_path(guides.first.slug), "help-#{chapter.key}" ] }
    [
      [ root_path, "home" ], [ features_path, "features" ], [ compare_path, "compare" ], [ open_source_path, "open-source" ],
      *Marketing::INDUSTRIES.map { |industry| [ industry_page_path(industry.slug), "for-#{industry.slug}" ] },
      [ help_path, "help" ], *guides, [ releases_path, "releases" ],
      [ legal_path("terms"), "legal" ], [ legal_path("privacy"), "legal" ], [ new_user_registration_path, "home" ]
    ]
  end
end
