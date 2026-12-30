require "test_helper"

# A file asked for without being signed in: a photo on a page left open overnight, or a download after signing out.
# It leads to the sign-in page, as any other page does.
class SignedOutFilesTest < ActionDispatch::IntegrationTest
  STREAMING = [ AttachmentsController, ExportsController ].freeze

  # Rails runs a streaming controller in the request's own thread in tests, which hides what this is about: Devise's
  # "sign in first" is a throw, and a throw can't leave the thread it's in. Production's threads, for these tests.
  setup do
    STREAMING.each { |controller| controller.define_method(:new_controller_thread) { |&action| original_new_controller_thread(&action) } }
    @org, @user, = setup_org
    @item = create_item(@org, name: "Grinder")
    @item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "icon.png", content_type: "image/png")
    @export = @org.exports.create!(user: @user, kind: "full_inventory", format: "xlsx", status: "completed", expires_at: 1.day.from_now)
    @export.file.attach(io: StringIO.new("workbook"), filename: "inventory.xlsx", content_type: ExportJob::CONTENT_TYPES["xlsx"])
  end

  teardown { STREAMING.each { |controller| controller.remove_method(:new_controller_thread) } }

  def org = { script_name: "/o/#{@org.slug}" }
  def photo = file_path(@item.photos.first.blob.signed_id, **org)

  def enter_password = post(user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } })

  test "signed out, a file, a download and the Exports page lead to the sign-in page" do
    [ photo, file_path("made-up"), export_path(@export, **org), exports_path(org) ].each do |address|
      get address
      assert_redirected_to "/users/sign_in", address
    end
  end

  test "so does a file asked for after being signed out from another device, or after the session ran out" do
    enter_password
    @user.user_sessions.active.sole.revoke!
    get photo
    assert_redirected_to "/users/sign_in"

    enter_password
    travel Devise.timeout_in + 1.minute do
      get photo
      assert_redirected_to photo, "Devise signs out a session that ran out, then asks for the same address again"
      follow_redirect!
      assert_redirected_to "/users/sign_in"
    end
  end

  # Turbo sends the sign-in form and ignores an answer that isn't a page, so the form would seem to do nothing.
  test "signing in then opens a page, never the file itself" do
    get photo
    enter_password
    assert_redirected_to "/o/#{@org.slug}/"
    delete destroy_user_session_path

    get export_path(@export, **org)
    enter_password
    assert_redirected_to exports_path(org), "the list the download is on"
    delete destroy_user_session_path

    get item_path(@item, **org)
    enter_password
    assert_redirected_to item_path(@item, **org), "a page is still gone back to"
  end

  test "signed in, files and downloads are sent as before" do
    enter_password
    get photo
    assert_response :success
    assert_equal "image/png", response.media_type
    get export_path(@export, **org)
    assert_response :success
    assert_equal "workbook", response.body
    get exports_path(org)
    assert_response :success
  end
end
