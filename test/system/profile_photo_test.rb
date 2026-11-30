require "application_system_test_case"

# The upload goes through Turbo in a real browser, which only sends the file
# from a multipart form.
class ProfilePhotoSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, = setup_org
    sign_in_as @user
  end

  test "add and remove your photo from Your account" do
    visit "/account"
    find("input[name=avatar]", visible: false).ancestor("form").then do |form|
      within(form) { attach_file "avatar", Rails.root.join("public/icon.png"), make_visible: true }
    end
    assert_text "Photo added."
    photo = find("main img[src*='/files/']")
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "photo didn't load" unless photo.evaluate_script("this.complete && this.naturalWidth > 0")
    end

    accept_confirm("Remove your photo?") { click_on "Remove" }
    assert_text "Photo removed."
    assert_no_selector "main img[src*='/files/']"
    assert_not @user.reload.avatar.attached?
  end
end
