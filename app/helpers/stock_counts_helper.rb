module StockCountsHelper
  # "40 min", "3 h", "3 h 40 min": how long counting took, on the finish screen's receipt.
  def duration_words(minutes)
    hours, rest = minutes.to_i.divmod(60)
    return "#{rest} min" if hours.zero?
    rest.zero? ? "#{hours} h" : "#{hours} h #{rest} min"
  end

  # Scans made with "All locations" selected need a place before they can be
  # counted; other found codes already know where they were scanned.
  def found_code_location_select(group, locations, id)
    return unless group.needs_location?
    select_tag :location_id, options_for_select(locations.map { |l| [ l.path_name, l.id ] }), include_blank: "Where was it?", required: true,
               class: "input h-9 py-0 w-auto max-w-56", id:, aria: { label: "Where #{group.value} was found" }
  end
end
