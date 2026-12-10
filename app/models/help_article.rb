# The help guides (ADR-039) are Markdown files in app/content/help with YAML
# front matter: title, summary, chapter, position, learn (what a reader will
# know afterwards), keywords (words people search for), and optionally features
# (shown inside an organization only when one of those modules is on) and
# audience: managers (left out for people on the crew screens, ADR-062). Support staff edit
# content without touching application code; SimpleMarkdown renders it.
class HelpArticle
  ROOT = Rails.root.join("app/content/help")

  Chapter = Data.define(:key, :title, :icon, :blurb)
  CHAPTERS = [
    Chapter.new("start", "Start here", "sparkles", "How Magpie fits together, your first count, setting up, and bringing your items across."),
    Chapter.new("items", "Items and places", "package", "Items, photos and barcodes, places inside places, custom fields, units and packs, sizes and colours, lots and serial numbers."),
    Chapter.new("stock", "Stock changes", "arrow-right-left", "Adding, removing, correcting and moving stock, using it on jobs, approvals, and the record of every change."),
    Chapter.new("counting", "Counting", "clipboard-check", "Counting together by scan or by hand, reviewing differences, schedules, and counting without a connection."),
    Chapter.new("ordering", "Ordering and receiving", "cart", "Minimums, what to reorder, purchase orders and deliveries, vendors, and sales from your till."),
    Chapter.new("checkouts", "Check-outs", "briefcase", "Tools and equipment out to people, with due dates, and back again."),
    Chapter.new("frontline", "Frontline staff", "users", "Simple screens with big buttons for the everyday jobs of the people on the floor."),
    Chapter.new("scanning", "Scanning and labels", "scan", "Phone cameras and hand scanners, and labels for items and shelves."),
    Chapter.new("reports", "Reports and alerts", "chart", "Every report and export, and the alerts that tell you when something needs doing."),
    Chapter.new("team", "Team, security and data", "shield", "People and roles, sign-in security, support access, organizations, your data and the API."),
    Chapter.new("troubleshooting", "Troubleshooting", "wrench", "When the camera won't scan or changes won't send.")
  ].freeze

  attr_reader :slug, :title, :summary, :chapter_key, :position, :learn, :keywords, :body, :features, :audience

  def self.all
    files = Dir[ROOT.join("*.md")]
    Rails.cache.fetch([ "help-articles", Brand.name, files.sum { |f| File.mtime(f).to_i }, files.size ]) do
      files.map { |path| from_file(path) }.sort_by(&:sort_key)
    end
  end

  def self.find(slug)
    all.find { |a| a.slug == slug.to_s } or raise ActiveRecord::RecordNotFound
  end

  # The guides for someone inside an organization: the modules it uses, and for the crew screens their own.
  def self.for_reader(features:, crew:) = all.select { |a| a.for_reader?(features:, crew:) }

  # [[chapter, guides], …] in reading order, leaving out empty chapters; `lead` puts one chapter first.
  def self.by_chapter(guides = all, lead: nil)
    groups = guides.group_by(&:chapter_key)
    chapters = CHAPTERS.partition { |c| c.key == lead }.flatten
    chapters.filter_map { |chapter| [ chapter, groups[chapter.key] ] if groups[chapter.key] }
  end

  # Guides with every word somewhere in them, best first: a match in the title
  # counts most, then keywords, the summary and the text.
  def self.search(query, guides = all)
    terms = terms(query)
    return guides if terms.empty?
    guides.filter_map { |a| (score = a.score(terms)) && [ a, score ] }.sort_by { |a, score| [ -score, a.sort_key ] }.map(&:first)
  end

  def self.terms(query) = query.to_s.downcase.split.first(6)

  def self.from_file(path, brand: Brand.name)
    raw = File.read(path)
    meta = {}
    if raw.start_with?("---")
      _, front, raw = raw.split(/^---\s*$/, 3)
      meta = YAML.safe_load(front) || {}
    end
    name = brand
    brand = ->(text) { text.is_a?(String) ? text.gsub("Magpie", name) : text }
    meta = meta.symbolize_keys.slice(:title, :summary, :chapter, :position, :learn, :keywords, :features, :audience)
    meta = meta.transform_values { |v| v.is_a?(Array) ? v.map(&brand) : brand.(v) }
    new(slug: File.basename(path, ".md"), body: brand.(raw.strip), **meta)
  end

  def initialize(slug:, body:, title: nil, summary: nil, chapter: nil, position: 0, learn: nil, keywords: nil, features: nil, audience: nil)
    @slug, @body = slug, body
    @features, @audience = Array(features).map(&:to_s), audience.to_s.presence
    @title = title || slug.humanize
    @summary, @chapter_key, @position = summary, chapter.presence || CHAPTERS.first.key, position.to_i
    @learn, @keywords = Array(learn), Array(keywords)
  end

  def chapter = CHAPTERS.find { |c| c.key == chapter_key } || CHAPTERS.first
  def sort_key = [ CHAPTERS.index(chapter), position, title ]

  def for_reader?(features:, crew:)
    (self.features.empty? || self.features.intersect?(Array(features))) && !(crew && audience == "managers")
  end

  def previous = neighbour(-1)
  def next = neighbour(1)

  def score(terms)
    return unless terms.all? { |t| haystack.include?(t) }
    name, words, about, words_read = title.downcase, keywords.join(" ").downcase, summary.to_s.downcase, text.downcase
    terms.sum { |t| (name.include?(t) ? 8 : 0) + (words.include?(t) ? 4 : 0) + (about.include?(t) ? 2 : 0) + [ words_read.scan(t).size, 5 ].min }
  end

  # The guide as a reader sees it, without Markdown: for search excerpts.
  def text
    @text ||= body.lines.reject { |l| l.match?(SimpleMarkdown::FIGURE) || l.match?(/\A\|\s*:?-/) }.join
      .gsub(/^\#{1,6} |^> |^[-*] |^\d+\. /, "").gsub(/\[([^\]]+)\]\([^)]*\)/, '\1').gsub(/\*\*|`|\|/, " ")
      .gsub(/(?<![*\w])\*([^*]+)\*(?![*\w])/, '\1').squish
  end

  def haystack = @haystack ||= [ title, summary, keywords.join(" "), learn.join(" "), text ].join(" ").downcase

  def document(**) = SimpleMarkdown.parse(body, **)

  # The guide as Markdown for AI assistants and other tools (/help/<slug>.md, llms-full.txt; ADR-084): its title and
  # summary, then the text with each screenshot (image: its name to a full address) and each link to another page
  # (link: a path to a full address) made absolute.
  def markdown(image:, link:)
    text = body.lines.map do |line|
      if (figure = line.match(SimpleMarkdown::FIGURE))
        alt, name, = figure.captures
        "![#{alt}](#{image.(name)})\n"
      else
        line.gsub(%r{\]\((/[^)\s]*)\)}) { "](#{link.(Regexp.last_match(1))})" }
      end
    end
    "# #{title}\n\n#{"> #{summary}\n\n" if summary.present?}#{text.join.strip}\n"
  end
  def html = document.html

  private

  def neighbour(step)
    list = self.class.all
    index = list.index { |a| a.slug == slug }
    index && (index + step).between?(0, list.size - 1) ? list[index + step] : nil
  end
end
