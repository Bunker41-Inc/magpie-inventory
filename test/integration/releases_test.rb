require "test_helper"

# What's new (/releases): every release's notes from CHANGELOG.md and the version this copy runs, linked from Help and
# the signed-out footers.
class ReleasesTest < ActionDispatch::IntegrationTest
  teardown { ENV.delete("PUBLIC_SITE") }

  test "lists every release newest first, marks the version in use, and leaves out Unreleased" do
    get releases_path
    assert_response :success
    assert_select "h1", "What's new"
    assert_select "p", text: /You're using version #{Regexp.escape(Changelog.version)}/
    versions = css_select("section[id^=v] h2 > span:first-child").map(&:text)
    assert_equal Changelog.releases.map { |r| "Version #{r.version}" }, versions
    assert_select "section[id=?] .badge-accent", "v#{Changelog.version}", text: "Current"
    assert_select "section[id='v1.0.0'] time[datetime=?]", "2026-11-30"
    assert_select "section[id='v1.0.0'] .prose-help li", minimum: 2
    assert_no_match(/Unreleased/, response.body)
    assert_no_match(/docker compose pull/, response.body) # the public site isn't a self-hosted copy
  end

  test "a self-hosted copy also says how to update it" do
    ENV["PUBLIC_SITE"] = "0"
    get releases_path
    assert_response :success
    assert_select "p code", "docker compose pull && docker compose up -d"
  end

  test "What's new is in the public site's top menu, and the version, linked to it, in the footers and at the foot of Help" do
    get root_path
    assert_select "header nav a[href=?]", releases_path, text: "What's new" # the menu on wider screens
    assert_select "header details a[href=?]", releases_path, text: "What's new" # and on phones
    assert_select "footer a[href=?]", releases_path, text: "Version #{Changelog.version}"

    get releases_path
    assert_select "header nav a[href=?][aria-current=page]", releases_path, text: "What's new"

    get help_path
    assert_select "p", text: /#{Regexp.escape(Brand.name)} #{Regexp.escape(Changelog.version)} · What's new/

    get new_user_session_path
    assert_select "footer a[href=?]", releases_path, text: "Version #{Changelog.version}"
  end

  test "Source code links to the version this copy runs, and each release to its own; a copy with its own repository links there" do
    tag = "https://github.com/Bunker41-Inc/magpie-inventory/tree/v#{Changelog.version}"
    get help_path
    assert_select "a[href=?]", tag, text: "Source code", minimum: 2 # Help's foot and the footer
    get releases_path
    Changelog.releases.each { |r| assert_select "section[id='#{r.anchor}'] a[href=?]", "https://github.com/Bunker41-Inc/magpie-inventory/tree/v#{r.version}" }

    ENV["SOURCE_CODE_URL"] = "https://git.example.com/our-magpie"
    get help_path
    assert_select "a[href=?]", "https://git.example.com/our-magpie", text: "Source code", minimum: 2
    get releases_path
    assert_select "a", text: /Source code for/, count: 0
  ensure
    ENV.delete("SOURCE_CODE_URL")
  end

  test "inside an organization it keeps the app around it" do
    org, user, = setup_org
    sign_in user
    get releases_path(script_name: "/o/#{org.slug}")
    assert_response :success
    assert_select "h1", "What's new"
    assert_select "nav a[href=?]", help_path(script_name: "/o/#{org.slug}")
  end
end
