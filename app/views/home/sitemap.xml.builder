# The public pages, for search engines (ADR-036).
xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  xml.url { xml.loc root_url }
  xml.url { xml.loc features_url }
  xml.url { xml.loc count_app_url }
  xml.url { xml.loc compare_url }
  Marketing::COMPETITORS.each { |competitor| xml.url { xml.loc alternative_url(competitor.slug) } }
  xml.url { xml.loc open_source_url }
  xml.url { xml.loc open_source_compared_url }
  xml.url { xml.loc sponsors_url }
  xml.url { xml.loc beta_url } if Beta.enabled?
  Marketing::INDUSTRIES.each { |industry| xml.url { xml.loc industry_page_url(industry.slug) } }
  xml.url { xml.loc canada_page_url }
  Marketing::CITIES.each { |city| xml.url { xml.loc city_page_url(city.slug) } }
  xml.url { xml.loc learn_url }
  LearnArticle.all.each do |article|
    xml.url do
      xml.loc learn_article_url(article.slug)
      article.updated and xml.lastmod(article.updated.iso8601)
    end
  end
  xml.url { xml.loc help_url }
  HelpArticle.all.each { |article| xml.url { xml.loc help_article_url(article.slug) } }
  xml.url do
    xml.loc releases_url
    (latest = Changelog.releases.first) and xml.lastmod(latest.date.iso8601)
  end
  %w[terms privacy].each { |page| xml.url { xml.loc legal_url(page) } }
end
