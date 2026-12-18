# The morning summary's lines (ADR-098): how far a new organization has got, in a few words.
module CheckInMailerHelper
  def check_in_business(organization) = Organization::USE_CASES[organization.use_case] || "No business type"

  def check_in_progress(row)
    imports = row.imports.map { |status, n| "#{n} #{status}" }.join(", ")
    counts = row.counts_started.zero? ? "no counts started" : "#{pluralize(row.counts_started, 'count')} started, #{row.counts_finished} finished"
    people = pluralize(row.members, "person", plural: "people")
    people += ", #{row.invited} invited" if row.invited.positive?
    seen = row.last_seen ? "last opened #{row.last_seen.strftime("%b %-d")}" : "not opened since signing up"
    [ row.items.zero? ? "no items" : pluralize(row.items, "item"), ("imports: #{imports}" if imports.present?), counts, people, seen ].compact.join(" · ")
  end
end
