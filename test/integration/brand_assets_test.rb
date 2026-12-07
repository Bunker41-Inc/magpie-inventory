require "test_helper"

# The logo, icons and PWA launch images the pages point at exist and are the
# sizes they claim (bin/rails brand:assets renders them).
class BrandAssetsTest < ActionDispatch::IntegrationTest
  def png_size(path)
    File.binread(path, 24, 0).unpack("x16NN")
  end

  def public_file(url) = Rails.public_path.join(url.delete_prefix("/"))

  # PNG colour type: 2 = RGB, 6 = RGBA.
  def png_color_type(path) = File.binread(path, 1, 25).unpack1("C")

  test "the manifest's icons exist at the sizes it declares, with a white launch screen" do
    get pwa_manifest_path(format: :json)
    manifest = response.parsed_body
    assert_equal Brand.background_color, manifest["background_color"]
    assert_equal "#ffffff", manifest["background_color"], "no cream (ADR-056)"
    assert manifest["icons"].any? { _1["purpose"] == "maskable" }
    manifest["icons"].each do |icon|
      file = public_file(icon["src"])
      assert file.exist?, "#{icon['src']} is missing"
      next if icon["sizes"] == "any"
      assert_equal icon["sizes"], png_size(file).join("x"), icon["src"]
    end
  end

  test "every iOS launch image the page links exists at its device's size, light first, then dark" do
    get root_path
    links = css_select("link[rel=apple-touch-startup-image]")
    assert_equal BrandHelper::SPLASH_SCREENS.size * 4, links.size
    dark = links.map { _1["media"].include?("prefers-color-scheme: dark") }
    assert_equal [ false ] * (links.size / 2) + [ true ] * (links.size / 2), dark,
                 "dark images follow the light ones, so the light ones still match if iOS ignores the colour scheme"
    assert links.none? { _1["media"].include?("prefers-color-scheme: light") }
    links.each do |link|
      file = public_file(link["href"])
      assert file.exist?, "#{link['href']} is missing"
      width, height = png_size(file)
      device = link["media"].match(/device-width: (\d+)px\) and \(device-height: (\d+)px\) and \(-webkit-device-pixel-ratio: (\d)\) and \(orientation: (\w+)/)
      w, h, ratio = device.captures.first(3).map(&:to_i)
      expected = device[4] == "portrait" ? [ w * ratio, h * ratio ] : [ h * ratio, w * ratio ]
      assert_equal expected, [ width, height ], link["href"]
    end
    assert_select "link[rel=apple-touch-icon][href='/apple-touch-icon.png']"
    assert_equal [ 180, 180 ], png_size(public_file("/apple-touch-icon.png"))
    assert public_file("/favicon.ico").exist?
  end

  test "the public site and other signed-out pages show the header logo, named once" do
    get root_path
    assert_select "header a svg[role=img][aria-label=?]", Brand.name, count: 1
    assert_select "svg[role=img][aria-label=?]", Brand.name, count: 1, message: "the footer's repeat isn't named again"

    get new_user_session_path
    assert_select "header a svg[role=img][aria-label=?]", Brand.name, count: 1
    assert_select "header a img[alt='']", count: 1
  end

  test "emails show the logo from an absolute URL, and internal PDFs carry it in the header" do
    org, user, = setup_org
    invitation = org.invitations.create!(email: "new-person@example.com", role: org.roles.find_by!(key: "member"), invited_by: user)
    html = InvitationMailer.with(invitation:, token: invitation.token).invite.html_part.body.decoded
    assert_match %r{<img alt="#{Brand.name}"[^>]+src="http://example\.com/assets/brand/logo-email-\h+\.png"}, html
    assert_includes Devise::Mailer.reset_password_instructions(user, "token").body.encoded, "logo-email"

    create_location(org, name: "Shelf")
    form = Counts::Create.new(organization: org, actor: org.memberships.first, scope_kind: "everything")
    assert form.save, form.errors.full_messages.to_sentence
    pdf = Counts::Report.pdf(form.count, Counts::Analysis.for(form.count), show_expected: true)
    assert_includes pdf, "/Subtype /Image"
  end

  test "store artwork is at sizes the stores accept, without transparency where they forbid it" do
    store = Rails.root.join("design/store")
    BrandAssets::Store::SETS.each do |folder, spec|
      shots = Dir[store.join(folder, "*.png")].sort
      assert_equal BrandAssets::Store::SLIDES.size, shots.size, folder
      shots.each do |shot|
        assert_equal [ spec[:width], spec[:height] ], png_size(shot), shot
        assert_equal 2, png_color_type(shot), "#{shot} must not have an alpha channel"
      end
    end
    assert_equal [ 1024, 500 ], png_size(store.join("google-play/feature-graphic.png"))
    assert_equal 2, png_color_type(store.join("google-play/feature-graphic.png"))
    assert_equal [ 512, 512 ], png_size(store.join("google-play/icon-512.png"))
    assert_equal 6, png_color_type(store.join("google-play/icon-512.png")), "Play asks for a 32-bit PNG"
    assert_equal [ 1024, 1024 ], png_size(store.join("app-store/icon-1024.png"))
    assert_equal 2, png_color_type(store.join("app-store/icon-1024.png"))
  end

  test "the sidebar shows the logo for signed-in members" do
    org, user, = setup_org
    sign_in user
    get dashboard_path(script_name: "/o/#{org.slug}")
    assert_select "aside[aria-label=Main] a svg[role=img][aria-label=?]", Brand.name
  end
end
