require "test_helper"

# The help guides (ADR-039): chapters of guides with what you'll learn,
# numbered sections and their contents, real screenshots, search, and
# previous/next, on the public site or inside an organization.
class HelpTest < ActionDispatch::IntegrationTest
  test "the guides' front page lists every chapter and guide, starting with the first steps" do
    get help_path
    assert_response :success
    assert_select "h1", /step by step/
    assert_select "header a", text: "Start free"
    HelpArticle.by_chapter.each do |chapter, guides|
      assert_select "section#chapter-#{chapter.key} h3", text: chapter.title
      guides.each { |g| assert_select "section#chapter-#{chapter.key} a[href=?]", help_article_path(g.slug) }
    end
    assert_select "#start-heading + ol li", 3
    assert_select "a[href=?]", help_article_path(HelpArticle.by_chapter.first.last.first.slug)
    assert_select "a[href^='mailto:']", text: "Contact support"
  end

  test "search lists the best match first with the words marked, or says nothing matched" do
    get help_path(q: "sortly")
    assert_select "#results-heading", /guides? for “sortly”/
    assert_select "ol li:first-child a[href=?]", help_article_path("moving-from-sortly")
    assert_select "ol li mark", text: /sortly/i
    assert_select "#chapters-heading", count: 0
    get help_path(q: "<b>zebra-crossing</b>")
    assert_select "#results-heading", "No guides for “<b>zebra-crossing</b>”"
    assert_no_match "<b>zebra", response.body
  end

  test "a guide opens with what you'll learn, its sections, and the way to the next guide" do
    guide = HelpArticle.find("counting")
    get help_article_path(guide.slug)
    assert_response :success
    assert_select "h1#guide-title", guide.title
    assert_select "nav[aria-label=Breadcrumb] a[href=?]", help_path(anchor: "chapter-counting"), text: "Counting"
    assert_select "#learn-heading", "After reading this guide, you'll know:"
    assert_select "#learn-heading + ul li", guide.learn.size
    toc = guide.document.toc
    assert_select ".guide h2[id=?] .guide-num", toc.first.id, text: "1"
    assert_select "nav[aria-label='On this page'] a[href=?]", "##{toc.first.id}", count: 2
    assert_select "nav[aria-label=Guides] a[aria-current=page][href=?]", help_article_path(guide.slug), count: 2
    assert_select "nav[aria-label='Previous and next guides'] a[rel=prev][href=?]", help_article_path(guide.previous.slug)
    assert_select "nav[aria-label='Previous and next guides'] a[rel=next][href=?]", help_article_path(guide.next.slug)
    assert_select "dialog.lightbox"
  end

  test "screenshots are framed, follow the theme, and open larger" do
    guide = HelpArticle.all.find { |g| g.body.match?(/^!\[[^\]]+\]\([a-z0-9-]+-phone /) && g.body.match?(/^!\[[^\]]+\]\([a-z0-9-]+(?<!-phone) /) }
    get help_article_path(guide.slug)
    assert_select "figure.guide-figure-window a.guide-shot.shot-window[data-action='lightbox#open'] .shot-bar"
    assert_select "figure.guide-figure-phone a.guide-shot.shot-phone"
    assert_select "figure.guide-figure picture source[media='(prefers-color-scheme: dark)'][srcset*='-dark']"
    assert_select "figure.guide-figure img[alt][width][height][loading=lazy]"
    assert_select "figure.guide-figure figcaption"
    assert_select ".guide-missing", count: 0
  end

  test "the first and last guides have only one neighbour, and a missing guide is not found" do
    first, last = HelpArticle.all.first, HelpArticle.all.last
    get help_article_path(first.slug)
    assert_select "a[rel=prev]", count: 0
    get help_article_path(last.slug)
    assert_select "a[rel=next]", count: 0
    get help_article_path("no-such-guide")
    assert_response :not_found
  end

  test "inside an organization the guides keep the app around them and their links stay inside it" do
    user = create_user
    org = create_organization(owner: user)
    sign_in user
    get help_article_path("counting", script_name: "/o/#{org.slug}")
    assert_response :success
    assert_select "header a", text: "Start free", count: 0
    assert_select "nav[aria-label=Guides] a[href=?]", "/o/#{org.slug}/help/updating-stock"
    linked = HelpArticle.find("counting").html[%r{href="/help/([a-z0-9-]+)}, 1]
    assert_select ".guide a[href=?]", "/o/#{org.slug}/help/#{linked}" if linked
  end
end
