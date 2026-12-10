# The inventory guides at /learn (ADR-085): how to count, reorder and look after stock well, whatever you use, each
# ending with how Magpie does it. Unlike the help guides (HelpArticle), they're for people who haven't chosen anything
# yet, which is how they find the product. Markdown files in app/content/learn with YAML front matter: title (the
# page's heading), search_title (what search results show), summary (the lede and search description), position,
# icon, keywords, help (the help guides its last section links to) and updated (when it was last checked).
class LearnArticle
  ROOT = Rails.root.join("app/content/learn")

  attr_reader :slug, :title, :search_title, :summary, :position, :icon, :keywords, :help_slugs, :updated, :body

  def self.all
    files = Dir[ROOT.join("*.md")]
    Rails.cache.fetch([ "learn-articles", Brand.name, files.sum { |f| File.mtime(f).to_i }, files.size ]) do
      files.map { |path| from_file(path) }.sort_by { |a| [ a.position, a.title ] }
    end
  end

  def self.find(slug)
    all.find { |a| a.slug == slug.to_s } or raise ActiveRecord::RecordNotFound
  end

  def self.from_file(path, brand: Brand.name)
    _, front, body = File.read(path).split(/^---\s*$/, 3)
    meta = YAML.safe_load(front, permitted_classes: [ Date ]).symbolize_keys
    named = ->(text) { text.is_a?(String) ? text.gsub("Magpie", brand) : text }
    new(slug: File.basename(path, ".md"), body: named.(body.to_s.strip), title: named.(meta[:title]), search_title: named.(meta[:search_title]),
        summary: named.(meta[:summary]), position: meta[:position], icon: meta[:icon], keywords: meta[:keywords], help: meta[:help], updated: meta[:updated])
  end

  def initialize(slug:, body:, title:, summary:, search_title: nil, position: 0, icon: nil, keywords: nil, help: nil, updated: nil)
    @slug, @body, @title, @summary = slug, body, title, summary
    @search_title, @position, @icon = search_title.presence || title, position.to_i, icon.presence || "file"
    @keywords, @help_slugs, @updated = Array(keywords), Array(help), updated
  end

  # The others, nearest in reading order first.
  def related(count = 3)
    others = self.class.all - [ self ]
    others.sort_by { |a| (a.position - position).abs }.first(count)
  end

  def ==(other) = other.is_a?(LearnArticle) && other.slug == slug
  alias eql? ==
  def hash = slug.hash

  def document(**) = SimpleMarkdown.parse(body, **)

  # As Markdown for AI assistants (/learn/<slug>.md, llms-full.txt): links to other pages made absolute (link: a path
  # to a full address).
  def markdown(link:)
    text = body.gsub(%r{\]\((/[^)\s]*)\)}) { "](#{link.(Regexp.last_match(1))})" }
    "# #{title}\n\n> #{summary}\n\n#{text}\n"
  end
end
