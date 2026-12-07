require "test_helper"

class HelpArticleTest < ActiveSupport::TestCase
  SHOTS = Rails.root.join("app/assets/images/help")

  test "every guide has what the guide page shows, in a chapter, in order" do
    guides = HelpArticle.all
    assert guides.size >= 40
    guides.each do |g|
      assert g.title.present? && g.summary.present?, g.slug
      assert HelpArticle::CHAPTERS.any? { |c| c.key == g.chapter_key }, "#{g.slug} has an unknown chapter #{g.chapter_key}"
      assert_includes 3..5, g.learn.size, "#{g.slug} should say what a reader will know (3 to 5 points)"
      assert g.learn.all?(String), "#{g.slug}: a learn point with \": \" in it reads as YAML key and value; quote it or reword"
      assert_no_match(/^# /, g.body, "#{g.slug} uses a single # heading; sections start at ##")
      assert g.document.toc.any?, "#{g.slug} has no sections"
      assert_no_match %r{<th scope="col"></th>}, g.html, "#{g.slug} has a table column without a heading"
    end
    assert_equal HelpArticle::CHAPTERS.map(&:key), HelpArticle.by_chapter.map { |c, _| c.key }, "every chapter has guides"
    guides.group_by(&:chapter_key).each do |chapter, list|
      assert_equal list.map(&:position).uniq.size, list.size, "positions repeat in #{chapter}"
    end
  end

  test "links between guides go to guides and sections that exist" do
    sections = HelpArticle.all.to_h { |g| [ g.slug, g.document.toc.map(&:id) ] }
    HelpArticle.all.each do |g|
      g.html.scan(%r{href="/help/([a-z0-9-]+)(?:#([a-z0-9-]+))?"}).each do |slug, anchor|
        assert sections.key?(slug), "#{g.slug} links to a missing guide #{slug}"
        assert_includes sections[slug], anchor, "#{g.slug} links to a missing section #{slug}##{anchor}" if anchor
      end
      g.html.scan(/href="#([a-z0-9-]+)"/).flatten.each { |anchor| assert_includes sections[g.slug], anchor, "#{g.slug} links to a missing section ##{anchor}" }
    end
  end

  test "every screenshot a guide shows has been captured, light and dark, and each is used once" do
    names = HelpArticle.all.flat_map { |g| g.body.scan(/^!\[[^\]]*\]\(([a-z0-9-]+)/).flatten }
    assert names.size >= 60
    assert_equal names.uniq, names, "a screenshot is used in more than one place"
    names.each do |name|
      assert SHOTS.join("#{name}.webp").exist?, "#{name}.webp is missing (script/help_screenshots.rb)"
      assert SHOTS.join("#{name}-dark.webp").exist?, "#{name}-dark.webp is missing (THEME=dark script/help_screenshots.rb)"
    end
    unused = Dir[SHOTS.join("*.webp")].map { |f| File.basename(f, ".webp").delete_suffix("-dark") }.uniq - names
    assert_empty unused, "screenshots no guide shows"
  end

  test "search puts a match in the title first and needs every word" do
    assert_equal "moving-from-sortly", HelpArticle.search("sortly").first.slug
    assert_equal "printing-labels", HelpArticle.search("printing labels").first.slug
    assert_empty HelpArticle.search("sortly zebra-crossing")
    assert_equal HelpArticle.all.size, HelpArticle.search("  ").size
  end

  test "the brand's name replaces Magpie" do
    path = Rails.root.join("tmp/help-brand-test-#{SecureRandom.hex(3)}.md")
    File.write(path, "---\ntitle: \"Magpie basics\"\nlearn: [\"How Magpie works\"]\n---\n## In Magpie\nText")
    guide = HelpArticle.from_file(path, brand: "Stockroom")
    assert_equal "Stockroom basics", guide.title
    assert_equal [ "How Stockroom works" ], guide.learn
    assert_includes guide.body, "In Stockroom"
  ensure
    File.delete(path) if path&.exist?
  end

  test "markdown is escaped and only safe links are kept" do
    html = SimpleMarkdown.render("Hello <script>alert(1)</script> [x](javascript:alert(1)) [ok](/help/x) **bold** `<b>`")
    assert_no_match(/<script>/, html)
    assert_no_match(/javascript:/, html.scan(/href="[^"]+"/).join)
    assert_match "<strong>bold</strong>", html
    assert_match "<code>&lt;b&gt;</code>", html
  end

  test "sections are numbered, linkable and listed" do
    doc = SimpleMarkdown.parse("Intro\n\n## Start a count\nText\n### Who counts\nMore\n### Who counts\n## Review **and** finish\nDone")
    assert_equal [ %w[start-a-count 1 2], %w[who-counts 1.1 3], %w[who-counts-2 1.2 3], %w[review-and-finish 2 2] ],
                 doc.toc.map { |h| [ h.id, h.number, h.level.to_s ] }
    assert_equal "Review and finish", doc.toc.last.text
    assert_includes doc.html, %(<h2 id="start-a-count"><a href="#start-a-count" class="guide-heading-link"><span class="guide-num">1</span> Start a count</a></h2>)
    assert_includes doc.html, "<p>Text</p>"
  end

  test "lists follow their sentence, steps are numbered, and lines of a paragraph join" do
    html = SimpleMarkdown.render("Pick one:\n- Added\n- Removed\n  for good\n\n1. Open it\n2. Save\n\nOne line\nand the next")
    assert_includes html, "<p>Pick one:</p>\n<ul><li>Added</li><li>Removed for good</li></ul>"
    assert_includes html, %(<ol role="list"><li>Open it</li><li>Save</li></ol>)
    assert_includes html, "<p>One line and the next</p>"
  end

  test "callouts, tables and screenshots" do
    figure = ->(name, alt, caption) { %(<figure data-name="#{name}" data-alt="#{ERB::Util.h(alt)}">#{ERB::Util.h(caption)}</figure>) }
    doc = SimpleMarkdown.parse(<<~MD, figure:, href: ->(path) { "/o/acme#{path}" })
      > Tip: Scan **twice**.

      > Warning: This changes stock.

      > A plain note

      | Role | Can |
      |---|---|
      | Owner | **Everything** |

      ![The count, with <b>3</b> lines](counts-review "Counts › Review")

      ![Not a shot](../../etc/passwd)

      See [Moving stock](/help/moving-stock#move-stock) or [the API](https://example.com/api).
    MD
    html = doc.html
    assert_includes html, %(<div class="callout callout-tip" role="note"><p><strong class="callout-label">Tip</strong> Scan <strong>twice</strong>.</p></div>)
    assert_includes html, %(class="callout callout-warning")
    assert_includes html, %(<div class="callout" role="note"><p>A plain note</p></div>)
    assert_includes html, %(<th scope="col">Role</th>)
    assert_includes html, "<td><strong>Everything</strong></td>"
    assert_includes html, %(<figure data-name="counts-review" data-alt="The count, with &lt;b&gt;3&lt;/b&gt; lines">Counts › Review</figure>)
    assert_no_match(/passwd/, html.scan(/<figure[^>]*>/).join)
    assert_includes html, %(<a href="/o/acme/help/moving-stock#move-stock">Moving stock</a>)
    assert_includes html, %(<a href="https://example.com/api">the API</a>)
  end
end
