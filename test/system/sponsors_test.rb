require "application_system_test_case"

# The sponsorship inquiry in a browser (ADR-097): what's wrong is said at the top, with focus there, passing axe, and
# fixing it sends the inquiry. The page itself is in the accessibility crawls (accessibility_pages_and_states_test.rb).
class SponsorsTest < ApplicationSystemTestCase
  include AccessibilityAudit
  include ActionMailer::TestHelper

  test "a mistake is listed at the top with focus there, each item leads to its field, and fixing it sends the inquiry" do
    visit sponsors_path(level: "technology")
    assert_select "Sponsorship level of interest", selected: "Technology Partner, $10,000 CAD a year"
    page.execute_script("document.getElementById('inquiry-form').noValidate = true")
    fill_in "Your name", with: "Avery Chen"
    fill_in "Work email", with: "avery at northwind"
    check "Hardware or equipment for testing"
    travel SponsorsController::MIN_SECONDS.seconds + 1
    click_on "Send inquiry"

    assert_selector "#inquiry-errors[role=alert]", text: "Company or organization can't be blank"
    assert_equal "inquiry-errors", page.evaluate_script("document.activeElement.id"), "focus moves to the list of mistakes"
    assert_equal [], axe_violations, "the form with its mistakes passes axe"
    within("#inquiry-errors") { click_link "Work email doesn't look like an email address" }
    assert_equal "sponsorship_inquiry_email", page.evaluate_script("document.activeElement.id")
    assert_checked_field "Hardware or equipment for testing"

    fill_in "Company or organization", with: "Northwind Scanners"
    fill_in "Work email", with: "avery@northwind.example"
    assert_enqueued_emails(1) do
      click_on "Send inquiry"
      assert_selector "h1", text: "Thank you. Your inquiry has been sent."
    end
    assert_equal [], axe_violations
  end
end
