require "test_helper"

# Profile photos: managed on Your account, shown wherever initials were, and
# served only to the person and to members of organizations they belong to.
class ProfilePhotoTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org(features: %w[pick_lists])
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def png = Rack::Test::UploadedFile.new(Rails.root.join("public/icon.png"), "image/png")
  def attach_photo(user) = user.avatar.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "me.png", content_type: "image/png")
  def photo_path(user, **options) = file_path(user.avatar.blob.signed_id, variant: :icon, **options)

  test "add, replace and remove your photo; a rejected file keeps the current one" do
    get account_path
    assert_select "form[action=?][enctype='multipart/form-data'] input[type=file][name=avatar]", account_photo_path
    assert_select "button", text: "Remove", count: 0

    patch account_photo_path
    assert_equal "Choose an image to upload.", flash[:alert]

    patch account_photo_path, params: { avatar: png }
    assert_redirected_to account_path
    assert_equal "Photo added.", flash[:notice]
    first_blob = @user.reload.avatar.blob
    assert first_blob

    svg = Rack::Test::UploadedFile.new(StringIO.new(+"<svg xmlns='http://www.w3.org/2000/svg'/>"), "image/svg+xml", original_filename: "me.svg")
    assert_no_difference("ActiveStorage::Blob.count") { patch account_photo_path, params: { avatar: svg } }
    assert_equal "Photo must be a PNG, JPEG or WebP image", flash[:alert]
    assert_equal first_blob, @user.reload.avatar.blob

    patch account_photo_path, params: { avatar: png }
    assert_equal "Photo replaced.", flash[:notice]
    assert_not_equal first_blob, @user.reload.avatar.blob

    # Outside an organization the page loads it without a prefix.
    get account_path
    assert_select "img[src=?]", photo_path(@user, script_name: "")
    get photo_path(@user, script_name: "")
    assert_response :success
    assert_equal "image/webp", response.media_type

    delete account_photo_path
    assert_equal "Photo removed.", flash[:notice]
    assert_not @user.reload.avatar.attached?
    get account_path
    assert_select "img[src*='/files/']", count: 0
  end

  test "shown in the sidebar, the People list and comments; initials for a former member" do
    attach_photo(@user)
    teammate = add_member(@org, create_user(name: "Rae Teammate")).user
    attach_photo(teammate)
    list = @org.pick_lists.create!(name: "Van")
    @org.comments.create!(commentable: list, user: teammate, body: "On it")

    get dashboard_path(org)
    assert_select "aside a[href=?] img[src=?]", "/o/#{@org.slug}/account", photo_path(@user, **org)
    get settings_members_path(org)
    assert_select "img[src=?]", photo_path(teammate, **org)
    get pick_list_path(list, **org)
    assert_select "#comments_pick_list_#{list.id} img[src=?]", photo_path(teammate, **org)
    get photo_path(teammate, **org)
    assert_response :success

    @org.memberships.find_by!(user: teammate).destroy!
    get pick_list_path(list, **org)
    assert_select "#comments_pick_list_#{list.id} img", count: 0
    assert_select "#comments_pick_list_#{list.id} span", text: "RT"
    get photo_path(teammate, **org)
    assert_response :not_found
  end

  test "someone else's photo is served only inside an organization you share" do
    stranger = create_user
    attach_photo(stranger)
    get photo_path(stranger, script_name: "")
    assert_response :not_found
    get photo_path(stranger, **org)
    assert_response :not_found

    # Sharing a different organization doesn't open it here.
    other = create_organization(owner: stranger)
    add_member(other, @user)
    get photo_path(stranger, **org)
    assert_response :not_found
    get photo_path(stranger, script_name: "/o/#{other.slug}")
    assert_response :success

    # Other files still need an organization in the path.
    item = create_item(@org, name: "Grinder")
    item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "grinder.png", content_type: "image/png")
    get file_path(item.photos.first.blob.signed_id, script_name: "")
    assert_response :not_found
    get file_path(item.photos.first.blob.signed_id, **org)
    assert_response :success
  end

  test "deleting your account removes the photo" do
    attach_photo(@user)
    @org.memberships.create!(user: create_user, role: @org.roles.find_by!(key: "owner")) # so you aren't the only owner
    perform_enqueued_jobs { delete account_path, params: { password: "correct horse battery" } }
    assert_not @user.reload.avatar.attached?
    assert_equal 0, ActiveStorage::Attachment.where(record: @user).count
  end
end
