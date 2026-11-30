require "application_system_test_case"

# The public site's product tour (ADR-038): tabs that follow the ARIA tabs
# pattern, by mouse and keyboard, and questions that open.
class PublicSiteTourTest < ApplicationSystemTestCase
  test "the product tour shows one screen at a time, by click or arrow keys" do
    visit "/"
    first, second, last = Marketing::FEATURES.values_at(0, 1, -1)
    within("#features") do
      assert_selector "[role=tab][aria-selected=true]", text: first.tab
      assert_selector "[role=tabpanel]", text: first.title, visible: true
      assert_no_selector "[role=tabpanel]", text: second.title, visible: true

      click_on second.tab
      assert_selector "[role=tab][aria-selected=true]", text: second.tab
      assert_selector "[role=tabpanel]", text: second.title, visible: true
      assert_no_selector "[role=tabpanel]", text: first.title, visible: true

      find("[role=tab]", text: second.tab).send_keys(:left)
      assert_selector "[role=tab][aria-selected=true][tabindex='0']", text: first.tab
      assert_equal first.tab, page.evaluate_script("document.activeElement.textContent").strip

      find("[role=tab]", text: first.tab).send_keys(:left)
      assert_selector "[role=tab][aria-selected=true]", text: last.tab
      assert_selector "[role=tabpanel]", text: last.title, visible: true
      assert_selector "[role=tab][tabindex='-1']", count: Marketing::FEATURES.size - 1
    end
  end

  test "questions open to their answers" do
    visit "/"
    question, answer = Marketing.faq.first
    assert_no_text answer
    find("summary", text: question).click
    assert_text answer
  end
end
