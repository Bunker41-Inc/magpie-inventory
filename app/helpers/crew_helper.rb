# Crew screens (ADR-033, ADR-034).
module CrewHelper
  WASTE_ICONS = { "expired" => "calendar", "spoiled" => "alert", "spilled" => "arrow-down", "made_wrong" => "undo",
                  "damage" => "alert", "loss" => "search" }.freeze
  USE_ICONS = { "job" => "wrench", "service" => "sparkles", "general" => "minus" }.freeze

  CrewJob = Data.define(:key, :label, :hint, :icon, :path)

  # The big buttons on this person's crew Home, in the business type's order.
  def crew_jobs
    @crew_jobs ||= Crew::Jobs.for(current_membership).map { |key| crew_job(key) }
  end

  def crew_job(key)
    preset = current_organization.preset
    case key
    when "count" then CrewJob.new(key, "Count", crew_count_hint, "clipboard-check", crew_count_path)
    when "waste" then profile = preset.write_off_profile; CrewJob.new(key, profile[:label], profile[:hint], "trash", waste_path)
    when "use" then profile = preset.use_profile; CrewJob.new(key, profile[:label], profile[:hint], USE_ICONS.fetch(preset.use), usage_path)
    when "deliveries" then CrewJob.new(key, "Delivery arrived", "Check in what came", "truck", deliveries_path)
    when "move" then CrewJob.new(key, "Move stock", "To another shelf or store", "arrow-right-left", new_transfer_path)
    when "restock" then CrewJob.new(key, "Restock my van", "Top up from the shop", "refresh", restock_path)
    when "checkout" then CrewJob.new(key, "Check out a tool", "Who has it, and till when", "log-out", new_checkout_path)
    when "checkin" then CrewJob.new(key, "Return a tool", "Back where it lives", "undo", checkouts_path)
    when "find" then CrewJob.new(key, "Find an item", "How many, and where", "search", search_path)
    end
  end

  def crew_job?(key) = crew_jobs.any? { |job| job.key == key }

  # Straight into the count when there's one to do; otherwise the list of counts.
  def crew_count_path
    crew_counts_to_do.one? ? stock_count_path(crew_counts_to_do.first) : stock_counts_path
  end

  # Crew can't start a count (a manager does), so the button says whether there's one to do.
  def crew_count_hint
    case crew_counts_to_do.size
    when 0 then "Nothing to count right now"
    when 1 then "1 count to do"
    else "#{crew_counts_to_do.size} counts to do"
    end
  end

  def crew_counts_to_do
    @crew_counts_to_do ||= Crew::Today.new(organization: current_organization, membership: current_membership).counts_to_do
  end

  # Deliveries: purchase orders to check in, or stock added by hand.
  def crew_deliveries? = Crew::Jobs.available?("deliveries", current_membership)

  # "expires tomorrow", "expired 2 days ago", in the organization's time zone.
  def expiry_words(date)
    days = (date - current_organization.zone.today).to_i
    case days
    when ..-2 then "expired #{-days} days ago"
    when -1 then "expired yesterday"
    when 0 then "expires today"
    when 1 then "expires tomorrow"
    else "expires in #{days} days"
    end
  end

  def expired_or_today?(date) = date <= current_organization.zone.today

  # One of the big everyday buttons on the crew Home (design direction D: the first, counting, in teal).
  def crew_tile(job, primary: false)
    surface = primary ? "bg-accent text-on-accent hover:bg-accent-hover" : "card hover:bg-hover"
    link_to job.path, class: "flex flex-col gap-2 p-4 min-h-32 rounded-2xl active:scale-[0.98] transition #{surface}" do
      safe_join([ tag.span(icon(job.icon), class: "size-11 rounded-xl flex items-center justify-center #{primary ? 'bg-on-accent/15' : 'bg-accent-soft text-accent-ink'}", aria: { hidden: true }),
                  tag.span(job.label, class: "mt-auto font-display text-[19px] font-bold leading-tight"),
                  tag.span(job.hint, class: "text-[13px] leading-snug #{'text-muted' unless primary}") ])
    end
  end
end
