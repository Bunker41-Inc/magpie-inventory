require "test_helper"

# The version (VERSION) and the release notes (CHANGELOG.md) change together in a release or hotfix branch
# (docs/RELEASING.md); the app shows both, so they mustn't disagree.
class ChangelogTest < ActiveSupport::TestCase
  test "VERSION is the newest release in CHANGELOG.md" do
    assert_match(/\A\d+\.\d+\.\d+\z/, Changelog.version)
    assert_equal Changelog.version, Changelog.releases.first.version,
      "VERSION says #{Changelog.version}, but CHANGELOG.md's newest release is #{Changelog.releases.first.version}"
  end

  test "releases are read newest first, with their dates and notes, and Unreleased is left out" do
    releases = Changelog.parse(<<~MD)
      # Changelog

      Intro.

      ## Unreleased

      * Not out yet.

      ## 1.2.0 (2026-12-10)

      * Something new
        over two lines.

      ## 1.1.0 (2026-12-02)

      The first one.
    MD
    assert_equal %w[1.2.0 1.1.0], releases.map(&:version)
    assert_equal Date.new(2026, 12, 10), releases.first.date
    assert_equal "* Something new\n  over two lines.", releases.first.markdown
    assert_equal "v1.1.0", releases.last.anchor
    assert_no_match "Not out yet", releases.map(&:markdown).join
  end
end
