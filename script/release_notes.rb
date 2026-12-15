# A release's CHANGELOG.md entry, for its GitHub Release (docs/RELEASING.md), with each wrapped paragraph and list
# item joined into one line, since GitHub shows every line break in release notes:
#
#   gh release create v2.3.14 --verify-tag --title "Magpie 2.3.14" --notes "$(ruby script/release_notes.rb 2.3.14)"
version = ARGV.fetch(0) { abort "Usage: ruby script/release_notes.rb X.Y.Z" }.delete_prefix("v")
changelog = File.read(File.expand_path("../CHANGELOG.md", __dir__))
entry = changelog[/^## #{Regexp.escape(version)} \(\d{4}-\d{2}-\d{2}\)\n(.*?)(?=^## |\z)/m, 1] or abort "CHANGELOG.md has no entry for #{version}"

lines = entry.strip.lines(chomp: true).each_with_object([]) do |line, joined|
  starts_something = line.strip.empty? || line.match?(/\A\s?([*-] |\d+\. |#|\||```)/) || line.match?(/\A\s{2,}[*-] /)
  if joined.any? && !joined.last.strip.empty? && !starts_something
    joined[-1] = "#{joined.last.rstrip} #{line.strip}"
  else
    joined << line
  end
end
puts lines.join("\n")
