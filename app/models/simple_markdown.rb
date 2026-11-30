# A deliberately small Markdown renderer for the trusted help guides (ADR-039):
# numbered section headings with ids (and a table of contents from them),
# paragraphs, lists, pipe tables, callouts ("> Tip: …"), screenshots
# ("![alt](name "caption")" on its own line), bold, italics, inline code and
# links (internal or http/https only).
# All text is HTML-escaped first; only the generated tags are emitted.
class SimpleMarkdown
  Heading = Data.define(:id, :number, :text, :level)
  Document = Data.define(:html, :toc)
  CALLOUTS = %w[Tip Note Warning].freeze
  FIGURE = /\A!\[([^\]]*)\]\(([a-z0-9-]+)(?:\s+"([^"]*)")?\)\s*\z/

  def self.render(markdown, **) = parse(markdown, **).html
  def self.parse(markdown, **) = new(**).parse(markdown)

  # figure: ->(name, alt, caption) { html } draws a screenshot; without it they're left out.
  # href: ->(path) { path } rewrites links that start with "/" (to keep a tenant's prefix).
  def initialize(figure: nil, href: nil)
    @figure, @href = figure, href
    @toc, @ids, @section, @subsection = [], Hash.new(0), 0, 0
  end

  def parse(markdown)
    html = groups(markdown.to_s.gsub("\r\n", "\n")).filter_map { |kind, lines| block(kind, lines) }.join("\n")
    Document.new(html: html.html_safe, toc: @toc)
  end

  private

  # Consecutive lines of the same kind make one block, so a list can follow
  # its sentence and a heading its paragraph without a blank line between.
  def groups(text)
    text.split("\n").each_with_object([]) do |line, out|
      kind = kind(line)
      if kind == :blank then out << [ :blank, [] ]
      elsif kind == :more && out.last && %i[ul ol text quote].include?(out.last[0]) then out.last[1] << line
      elsif out.last && out.last[0] == kind && %i[ul ol text quote table].include?(kind) then out.last[1] << line
      else out << [ kind == :more ? :text : kind, [ line ] ]
      end
    end
  end

  def kind(line)
    case line
    when /\A\s*\z/ then :blank
    when /\A\#{1,6} \S/ then :heading
    when /\A[-*] \S/ then :ul
    when /\A\d+\. \S/ then :ol
    when /\A\|/ then :table
    when /\A>/ then :quote
    when FIGURE then :figure
    when /\A\s+\S/ then :more
    else :text
    end
  end

  def block(kind, lines)
    case kind
    when :heading then heading(lines.first)
    when :ul then list("ul", lines, /\A[-*] /)
    when :ol then list("ol", lines, /\A\d+\. /)
    when :table then table(lines)
    when :quote then callout(lines.map { |l| l.sub(/\A>\s?/, "") }.join(" ").strip)
    when :figure then figure(lines.first)
    when :text then "<p>#{inline(lines.map(&:strip).join(' '))}</p>"
    end
  end

  def heading(line)
    hashes, raw = line.split(" ", 2)
    level = hashes.length <= 2 ? 2 : 3
    text = raw.strip
    if level == 2
      @section += 1
      @subsection = 0
      number = @section.to_s
    else
      @subsection += 1
      number = @section.zero? ? @subsection.to_s : "#{@section}.#{@subsection}"
    end
    id = unique_id(plain(text))
    @toc << Heading.new(id:, number:, text: plain(text), level:)
    %(<h#{level} id="#{id}"><a href="##{id}" class="guide-heading-link"><span class="guide-num">#{number}</span> #{inline(text, links: false)}</a></h#{level}>)
  end

  def list(tag, lines, marker)
    items = lines.each_with_object([]) do |line, out|
      line.match?(marker) ? out << line.sub(marker, "").strip : out[-1] = "#{out[-1]} #{line.strip}"
    end
    "<#{tag}#{' role="list"' if tag == "ol"}>#{items.map { |item| "<li>#{inline(item)}</li>" }.join}</#{tag}>"
  end

  def table(lines)
    rows = lines.map { |l| l.strip.delete_prefix("|").delete_suffix("|").split("|").map(&:strip) }
    return "<p>#{inline(lines.join(' '))}</p>" unless rows.size >= 2 && rows[1].all? { |c| c.match?(/\A:?-+:?\z/) }
    head = rows[0].map { |c| %(<th scope="col">#{inline(c)}</th>) }.join
    body = rows[2..].map { |r| "<tr>#{r.map { |c| "<td>#{inline(c)}</td>" }.join}</tr>" }.join
    %(<div class="guide-table" tabindex="0"><table><thead><tr>#{head}</tr></thead><tbody>#{body}</tbody></table></div>)
  end

  def callout(text)
    label = CALLOUTS.find { |name| text.match?(/\A#{name}:\s/i) }
    return %(<div class="callout" role="note"><p>#{inline(text)}</p></div>) unless label
    rest = text.sub(/\A#{label}:\s*/i, "")
    %(<div class="callout callout-#{label.downcase}" role="note"><p><strong class="callout-label">#{label}</strong> #{inline(rest)}</p></div>)
  end

  def figure(line)
    alt, name, caption = line.match(FIGURE).captures
    @figure&.call(name, plain(alt), caption && plain(caption))
  end

  def unique_id(text)
    base = text.delete("'’").parameterize.presence || "section"
    @ids[base] += 1
    @ids[base] == 1 ? base : "#{base}-#{@ids[base]}"
  end

  # Markdown in a heading or caption, as the words a reader sees.
  def plain(text)
    text.gsub(/\[([^\]]+)\]\([^)]*\)/, '\1').gsub(/\*\*|`/, "").gsub(/(?<![*\w])\*([^*]+)\*(?![*\w])/, '\1').strip
  end

  def inline(text, links: true)
    codes = []
    escaped = ERB::Util.html_escape(text).to_str.gsub(/`([^`]+)`/) { codes << $1; "\u0000#{codes.size - 1}\u0000" }
    escaped = escaped
      .gsub(/\*\*([^*]+)\*\*/) { "<strong>#{$1}</strong>" }
      .gsub(/(?<![*\w])\*([^*]+)\*(?![*\w])/) { "<em>#{$1}</em>" }
      .gsub(/\[([^\]]+)\]\(([^)\s]+)\)/) { links ? link($1, $2) : $1 }
    escaped.gsub(/\u0000(\d+)\u0000/) { "<code>#{codes[$1.to_i]}</code>" }
  end

  def link(label, href)
    return label unless href.match?(%r{\A(/|https?://|#)})
    href = ERB::Util.html_escape(@href.call(CGI.unescapeHTML(href))) if @href && href.start_with?("/")
    %(<a href="#{href}">#{label}</a>)
  end
end
