require "application_system_test_case"

# The help guides (ADR-039) in a browser: "On this page" follows the reader,
# screenshots open larger and close back to where they were, the search
# answers as you type, and the guide lists fold away on a phone.
class HelpGuidesTest < ApplicationSystemTestCase
  test "the section being read is marked in On this page" do
    guide = HelpArticle.find("counting")
    toc = guide.document.toc.select { |h| h.level == 2 }
    visit "/help/counting"
    within("nav[aria-label='On this page']", match: :first, visible: true) do
      assert_selector "a[aria-current=location]", text: toc.first.text
    end
    page.execute_script("document.getElementById(#{toc.last.id.to_json}).scrollIntoView()")
    within("nav[aria-label='On this page']", match: :first, visible: true) do
      assert_selector "a[aria-current=location]", text: toc.last.text
      assert_selector "a[aria-current=location]", count: 1
    end
  end

  test "a screenshot opens larger and closes back to its link" do
    visit "/help/counting"
    shot = first("a.guide-shot")
    alt = shot.find("img")[:alt]
    shot.click
    within("dialog.lightbox[open]") do
      assert_equal alt, find("img")[:alt]
      find("button[aria-label=Close]").click
    end
    assert_no_selector "dialog.lightbox[open]"
    assert_equal alt, page.evaluate_script("document.activeElement.querySelector('img')?.alt")
  end

  test "searching as you type keeps the box and shows the best match" do
    visit "/help"
    find("#help-search").send_keys("sortly")
    assert_selector "#results-heading", text: "for “sortly”"
    assert_selector "ol li:first-child", text: "Moving from Sortly"
    assert_equal "help-search", page.evaluate_script("document.activeElement.id")
  end

  test "on a phone, every guide and the guide's sections fold into lists that open" do
    page.current_window.resize_to(390, 844)
    visit "/help/counting"
    assert_no_selector "[data-help-sidebar]", visible: true
    find("summary", text: "All guides").click
    assert_selector "nav[aria-label=Guides] a[aria-current=page]", text: "Counting your inventory", visible: true
    find("summary", text: "On this page").click
    assert_selector "nav[aria-label='On this page'] a", text: HelpArticle.find("counting").document.toc.first.text, visible: true
  ensure
    page.current_window.resize_to(1400, 1000)
  end
end
