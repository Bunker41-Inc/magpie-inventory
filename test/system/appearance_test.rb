require "application_system_test_case"

# Account › Appearance. Its options are button_to forms inside a segmented
# control; the selected one must look selected.
class AppearanceTest < ApplicationSystemTestCase
  setup do
    @org, @user, = setup_org
    @user.update!(preferences: { "theme" => "light" })
    sign_in_as @user
  end

  def style(label, property) = evaluate_script("getComputedStyle([...document.querySelectorAll('.segmented button')].find(b => b.textContent.trim() == '#{label}')).#{property}")

  test "the chosen theme is highlighted, and choosing another applies it" do
    visit "/account"
    assert_selector "button[aria-pressed=true]", text: "Light"
    assert_equal "12px", style("Automatic", "paddingLeft"), "options are padded apart, not run together"
    assert_not_equal style("Automatic", "backgroundColor"), style("Light", "backgroundColor"), "the chosen one stands out"
    assert_equal "light", find("html")["data-theme"]

    click_on "Automatic"
    assert_selector "button[aria-pressed=true]", text: "Automatic"
    assert_equal "", find("html")["data-theme"].to_s, "follows the device"
    assert_equal "system", @user.reload.theme
  end
end
