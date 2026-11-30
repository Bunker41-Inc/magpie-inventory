require "test_helper"

# The organization logo: managed in settings, served only to members, shown
# in the switcher and on every PDF in place of Magpie's.
class OrganizationLogoTest < ActionDispatch::IntegrationTest
  MAGPIE_LOGO = [ 600, 216 ].freeze # app/assets/images/brand/logo-print.png
  ORGANIZATION_LOGO = [ 512, 512 ].freeze # public/icon.png, under the print variant's limit

  setup do
    @org, @user, @owner = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }
  def png = Rack::Test::UploadedFile.new(Rails.root.join("public/icon.png"), "image/png")
  def attach_logo(organization) = organization.logo.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "logo.png", content_type: "image/png")

  test "add, replace and remove the logo; a rejected file keeps the current one" do
    get settings_organization_path(org)
    assert_select "form[action=?][enctype='multipart/form-data'] input[type=file][name=logo]", settings_logo_path(org)

    patch settings_logo_path(org)
    assert_equal "Choose an image to upload.", flash[:alert]

    patch settings_logo_path(org), params: { logo: png }
    assert_redirected_to settings_organization_path(org)
    assert_equal "Logo added.", flash[:notice]
    first_blob = @org.reload.logo.blob
    assert first_blob

    svg = Rack::Test::UploadedFile.new(StringIO.new(+"<svg xmlns='http://www.w3.org/2000/svg'/>"), "image/svg+xml", original_filename: "logo.svg")
    assert_no_difference("ActiveStorage::Blob.count") { patch settings_logo_path(org), params: { logo: svg } }
    assert_equal "Logo must be a PNG, JPEG or WebP image", flash[:alert]
    assert_equal first_blob, @org.reload.logo.blob

    patch settings_logo_path(org), params: { logo: png }
    assert_equal "Logo replaced.", flash[:notice]
    assert_not_equal first_blob, @org.reload.logo.blob

    get settings_organization_path(org)
    assert_select "button", text: "Remove"
    delete settings_logo_path(org)
    assert_equal "Logo removed.", flash[:notice]
    assert_not @org.reload.logo.attached?
  end

  test "only people who manage settings can change it" do
    sign_in add_member(@org, nil, "member").user
    patch settings_logo_path(org), params: { logo: png }
    assert_equal "You don't have permission to do that", flash[:alert]
    assert_not @org.reload.logo.attached?
  end

  test "the switcher shows each logo from its own organization, served only to members" do
    attach_logo(@org)
    other = create_organization(name: "Other shop")
    add_member(other, @user, "member")
    attach_logo(other)

    get dashboard_path(org)
    assert_select "aside details summary img[src^=?]", "/o/#{@org.slug}/files/"
    assert_select "aside details a[href=?] img[src^=?]", "/o/#{other.slug}/", "/o/#{other.slug}/files/"

    # Loading another organization's logo isn't a visit: where you land next
    # time stays the same.
    get file_path(other.logo.blob.signed_id, variant: "icon", script_name: "/o/#{other.slug}")
    assert_response :success
    assert_equal "image/webp", response.media_type
    assert_equal @org.id, @user.reload.last_organization_id

    # A variant the logo doesn't have serves the original rather than failing.
    get file_path(@org.logo.blob.signed_id, variant: "thumb", **org)
    assert_equal "image/png", response.media_type

    outsider_org, outsider, = setup_org
    sign_in outsider
    get file_path(@org.logo.blob.signed_id, **org)
    assert_response :not_found
    get file_path(@org.logo.blob.signed_id, script_name: "/o/#{outsider_org.slug}")
    assert_response :not_found
  end

  test "purchase orders carry the logo" do
    po = @org.purchase_orders.create!(vendor: @org.vendors.create!(name: "Supplier"))
    assert_not_includes Purchasing::Pdf.render(po), "/Subtype /Image"
    attach_logo(@org)
    assert_equal [ ORGANIZATION_LOGO ], image_sizes(Purchasing::Pdf.render(po.reload))
  end

  test "pick sheets, count sheets and report PDFs swap Magpie's logo for the organization's" do
    loc = create_location(@org, name: "Shelf")
    item = create_item(@org, name: "Gloves")
    stock!(item, loc, 3, actor: @owner)
    list = @org.pick_lists.create!(name: "Van")
    list.lines.create!(item:, location: loc, quantity_requested: 1)
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything")
    assert form.save, form.errors.full_messages.to_sentence
    pdfs = lambda do
      { pick: Picking::Sheet.render(list.reload),
        count: Counts::Report.pdf(form.count.reload, Counts::Analysis.for(form.count), show_expected: true),
        report: get(report_path("inventory_summary", **org, format: :pdf)) && response.body }
    end

    pdfs.call.each { |kind, pdf| assert_equal [ MAGPIE_LOGO ], image_sizes(pdf), kind }
    attach_logo(@org)
    pdfs.call.each { |kind, pdf| assert_equal [ ORGANIZATION_LOGO ], image_sizes(pdf), kind }
  end

  private

  # The pixel size of each image embedded in a PDF, leaving out transparency
  # masks (Prawn writes image dictionaries uncompressed).
  def image_sizes(pdf)
    pdf = pdf.b
    masks = pdf.scan(%r{/SMask (\d+) 0 R}).flatten
    pdf.scan(%r{^(\d+) 0 obj\n<<(.*?)\n>>\nstream}m).filter_map do |number, dict|
      next unless dict.include?("/Subtype /Image") && masks.exclude?(number)
      %w[Width Height].map { |key| dict[%r{^/#{key} (\d+)$}, 1].to_i }
    end
  end
end
