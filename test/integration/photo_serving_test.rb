require "test_helper"

# Item photos load fast (ADR-087): both sizes are made as a photo is added, the browser keeps each file a year on the
# device, and a photo already sized is served in few queries. Who may see a file is checked as before
# (tenant_isolation_test, organization_logo_test, profile_photo_test).
class PhotoServingTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @item = create_item(@org, name: "Grinder")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def made?(photo, size) = photo.blob.variant_records.exists?(variation_digest: photo.variant(size).variation.digest)

  # Rails writes the directives in its own order.
  def cache_control = response.headers["Cache-Control"].to_s.split(/,\s*/).sort

  YEAR_ON_THIS_DEVICE = %w[immutable max-age=31536000 private].freeze

  def add_photo
    @item.photos.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "icon.png", content_type: "image/png")
    @item.photos.first
  end

  test "adding a photo makes its thumbnail and its item-page size in the background" do
    assert_enqueued_jobs 2, only: ActiveStorage::TransformJob do
      add_photo
    end
    photo = @item.photos.first
    perform_enqueued_jobs(only: ActiveStorage::TransformJob)
    assert made?(photo, :thumb)
    assert made?(photo, :medium)
  end

  test "a photo is kept a year on the device, never in a shared cache" do
    photo = add_photo
    perform_enqueued_jobs(only: ActiveStorage::TransformJob)
    %w[thumb medium].each do |size|
      get file_path(photo.blob.signed_id, variant: size, **org)
      assert_response :success
      assert_equal "image/webp", response.media_type
      assert_equal YEAR_ON_THIS_DEVICE, cache_control
    end
    get file_path(photo.blob.signed_id, **org)
    assert_equal "image/png", response.media_type
    assert_equal YEAR_ON_THIS_DEVICE, cache_control
  end

  test "a thumbnail already made is served in eight queries: four to sign in, three to check the photo, one for the file" do
    photo = add_photo
    perform_enqueued_jobs(only: ActiveStorage::TransformJob)
    get file_path(photo.blob.signed_id, variant: "thumb", **org) # warm: the first request loads the schema
    # Every query counts, "cached" or not: a test's requests share one connection, whose cache marks the repeat's
    # queries cached though production runs them all.
    queries = []
    counter = ->(event) { queries << event.payload[:name] unless %w[SCHEMA TRANSACTION].include?(event.payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      get file_path(photo.blob.signed_id, variant: "thumb", **org)
    end
    assert_response :success
    assert_operator queries.size, :<=, 8, queries.join("\n") # 11 before ADR-087
  end

  test "a size not made yet is made when it's first asked for" do
    photo = add_photo # its background jobs never ran
    assert_not made?(photo, :thumb)
    get file_path(photo.blob.signed_id, variant: "thumb", **org)
    assert_response :success
    assert_equal "image/webp", response.media_type
    assert made?(photo, :thumb)
  end

  test "someone outside the organization gets nothing, cached or not" do
    photo = add_photo
    perform_enqueued_jobs(only: ActiveStorage::TransformJob)
    other, outsider, = setup_org
    sign_in outsider
    get file_path(photo.blob.signed_id, variant: "thumb", script_name: "/o/#{other.slug}")
    assert_response :not_found
    assert_no_match(/max-age=31536000/, response.headers["Cache-Control"].to_s)
  end
end
