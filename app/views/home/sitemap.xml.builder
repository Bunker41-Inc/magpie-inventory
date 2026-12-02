# The public pages, for search engines (ADR-036).
xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  xml.url { xml.loc root_url }
  xml.url { xml.loc features_url }
  xml.url { xml.loc compare_url }
  xml.url { xml.loc open_source_url }
  xml.url { xml.loc beta_url } if Beta.enabled?
  Marketing::INDUSTRIES.each { |industry| xml.url { xml.loc industry_page_url(industry.slug) } }
  HelpArticle.all.each { |article| xml.url { xml.loc help_article_url(article.slug) } }
  xml.url { xml.loc releases_url }
  %w[terms privacy].each { |page| xml.url { xml.loc legal_url(page) } }
end
