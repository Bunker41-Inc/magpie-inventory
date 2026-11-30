# Crew screens (ADR-033, ADR-034).
module CrewHelper
  WASTE_ICONS = { "expired" => "calendar", "spoiled" => "alert", "spilled" => "arrow-down", "made_wrong" => "undo",
                  "damage" => "alert", "loss" => "search" }.freeze
  USE_ICONS = { "job" => "wrench", "service" => "sparkles", "general" => "minus" }.freeze

  CrewJob = Data.define(:key, :label, :hint, :icon, :path)

  # The big buttons on this person's crew Home, in their role's order.
  def crew_jobs
    @crew_jobs ||= Crew::Jobs.for(current_membership).map { |key| crew_job(key) }
  end

  def crew_job(key)
    preset = current_organization.preset
    case key
    when "waste" then profile = preset.write_off_profile; CrewJob.new(key, profile[:label], profile[:hint], "trash", waste_path)
    when "use" then profile = preset.use_profile; CrewJob.new(key, profile[:label], profile[:hint], USE_ICONS.fetch(preset.use), usage_path)
    when "pick" then CrewJob.new(key, "Pick an order", "Gather what's on a pick list", "list-checks", pick_lists_path(mine: 1))
    when "deliveries" then CrewJob.new(key, "Delivery arrived", "Check in what came", "truck", deliveries_path)
    when "move" then CrewJob.new(key, "Move stock", "To another shelf or store", "arrow-right-left", new_transfer_path)
    when "restock" then CrewJob.new(key, "Restock my van", "Top up from the shop", "refresh", restock_path)
    when "checkout" then CrewJob.new(key, "Check out a tool", "Who has it, and till when", "log-out", new_checkout_path)
    when "checkin" then CrewJob.new(key, "Return a tool", "Back where it lives", "undo", checkouts_path)
    when "find" then CrewJob.new(key, "Find an item", "How many, and where", "search", search_path)
    end
  end

  def crew_job?(key) = crew_jobs.any? { |job| job.key == key }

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

  # One of the big everyday buttons on the crew Home.
  def crew_tile(job)
    link_to job.path, class: "card flex flex-col gap-2 p-4 min-h-28 hover:bg-fill active:scale-[0.98] transition-transform" do
      safe_join([ tag.span(icon(job.icon), class: "size-11 rounded-xl bg-accent-soft text-accent-ink flex items-center justify-center", aria: { hidden: true }),
                  tag.span(job.label, class: "text-[17px] font-semibold leading-tight"),
                  tag.span(job.hint, class: "text-[13px] text-muted leading-snug") ])
    end
  end
end
