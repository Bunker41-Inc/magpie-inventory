module StockCountsHelper
  # Scans made with "All locations" selected need a place before they can be
  # counted; other found codes already know where they were scanned.
  def found_code_location_select(group, locations, id)
    return unless group.needs_location?
    select_tag :location_id, options_for_select(locations.map { |l| [ l.path_name, l.id ] }), include_blank: "Where was it?", required: true,
               class: "input h-9 py-0 w-auto max-w-56", id:, aria: { label: "Where #{group.value} was found" }
  end
end
