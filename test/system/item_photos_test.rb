require "application_system_test_case"

# Uploads go through Turbo in a real browser, which only sends files from a
# multipart form; request tests can't catch a form that leaves them out.
class ItemPhotosTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @item = create_item(@org, name: "Grinder")
    sign_in_as @user
  end

  test "add and remove photos and files from the item page" do
    visit in_org(@org, "/items/#{@item.id}")
    within(upload_form("photos")) { attach_file "files[]", Rails.root.join("public/icon.png"), make_visible: true }
    assert_text "Photo added."
    photo = find("img[alt='Photo of Grinder']")
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "photo didn't load" unless photo.evaluate_script("this.complete && this.naturalWidth > 0")
    end

    dismiss_confirm { find("button[aria-label='Remove photo']").click }
    assert_selector "img[alt='Photo of Grinder']"
    accept_confirm("Remove this photo? It can't be restored.") { find("button[aria-label='Remove photo']").click }
    assert_text "Photo removed."
    assert_no_selector "img[alt='Photo of Grinder']"
    assert_not @item.reload.photos.attached?

    within(upload_form("attachments")) { attach_file "files[]", Rails.root.join("test/fixtures/files/sortly_export.csv"), make_visible: true }
    assert_text "File attached."
    assert_link "sortly_export.csv"

    accept_confirm("Remove sortly_export.csv? It can't be restored.") { find("button[aria-label='Remove sortly_export.csv']").click }
    assert_text "File removed."
    assert_no_link "sortly_export.csv"
    assert_not @item.reload.attachments.attached?
  end

  private

  def upload_form(kind) = find("input[name=kind][value=#{kind}]", visible: false).ancestor("form")
end
