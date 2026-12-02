# The version this copy runs and what changed in each release. VERSION holds the version and CHANGELOG.md the notes;
# both change in a release or hotfix branch (docs/RELEASING.md), and a test keeps them agreeing. Shown at /releases
# ("What's new") and at the foot of Help. Read from files rather than git because the image is built without .git.
module Changelog
  Release = Data.define(:version, :date, :markdown) do
    def anchor = "v#{version}"
  end

  # A released section's heading, "## 1.2.3 (2026-12-02)". Anything else ("## Unreleased") isn't shown.
  HEADING = /\A## (\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2})\)\s*\z/

  module_function

  def version = read("VERSION").strip

  # Newest first, as CHANGELOG.md lists them.
  def releases = parse(read("CHANGELOG.md"))

  def parse(text)
    text.split("\n").slice_before(/\A## /).filter_map do |heading, *body|
      next unless (match = heading.match(HEADING))
      Release.new(version: match[1], date: Date.iso8601(match[2]), markdown: body.join("\n").strip)
    end
  end

  def read(name)
    path = Rails.root.join(name)
    Rails.env.development? ? path.read : (@files ||= {})[name] ||= path.read.freeze
  end
end
