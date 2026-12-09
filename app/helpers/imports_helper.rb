module ImportsHelper
  # Where the stock goes, in one line above the preview, so it's seen on a phone where the Location column is off
  # the screen: "12 rows → Bean There Café › Fridge (5), Back room (7)". Places shared by every row are said once.
  def import_places_summary(totals)
    places = Array(totals["places"])
    return if places.empty?
    rows = places.sum { |_, count| count }
    prefix = shared_start(places.map(&:first))
    parts = places.map do |names, count, new_place|
      label = names.drop(prefix.size).join(" › ")
      "#{label} (#{[ (new_place ? 'new' : nil), count ].compact.join(', ')})"
    end
    "#{pluralize(rows, 'row')} → #{[ prefix.join(' › ').presence, parts.join(", ") ].compact.join(' › ')}"
  end

  # The new units an import makes, said before it makes them: "Bag, Carton (whole numbers), Gallon (2 decimal places)".
  def import_new_units(totals)
    units = Array(totals["new_units"])
    return if units.empty?
    units.group_by { |u| u["decimal_places"].to_i }.sort.map do |places, same|
      "#{same.map { |u| u['name'] }.sort.to_sentence} (#{places.zero? ? 'whole numbers' : pluralize(places, 'decimal place')})"
    end.join("; ")
  end

  # "12oz hot cups come in a sleeve of 50, 12oz lids in a sleeve of 100".
  def import_packs(totals)
    packs = Array(totals["packs"])
    return if packs.empty?
    said = packs.first(3).each_with_index.map do |(name, pack, count), index|
      "#{name}#{index.zero? ? ' come' : ''} in a #{pack.downcase} of #{Quantity.format(count)}"
    end
    more = totals["pack_rows"].to_i - said.size
    (said + (more.positive? ? [ "#{pluralize(more, 'more row')} like them" ] : [])).to_sentence
  end

  private

  # The names every path starts with, unless a row goes to that place itself (then each is said in full).
  def shared_start(paths)
    return [] if paths.size < 2
    shared = paths.map { |p| p[0...-1] }.reduce { |a, b| a.take_while.with_index { |name, i| b[i] == name } }
    paths.any? { |p| p.size <= shared.size } ? [] : shared
  end
end
