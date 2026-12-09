# Home (design direction D, ADR-056): "What do you need to do?" as big job
# buttons, the magpie's line, and the stock-health ring.
module HomeHelper
  HomeJob = Data.define(:key, :label, :hint, :icon, :path, :badge)

  TILES = 4

  # The manager Home's big buttons: count, move, receive and use, or the next
  # job this person can do when one of those isn't theirs. The rest are
  # smaller buttons underneath (home_more_jobs).
  def home_jobs = available_home_jobs.first(TILES)
  def home_more_jobs = available_home_jobs.drop(TILES)

  NUMBER_WORDS = %w[No One Two Three Four Five Six Seven Eight Nine Ten].freeze

  # The magpie on top of Needs you (ADR-060): how many things are waiting, in words.
  def needs_you_line(count)
    return "Nothing needs you right now. Nice." if count.zero?
    "#{NUMBER_WORDS[count] || count} #{count == 1 ? 'thing needs' : 'things need'} you."
  end

  # The magpie with a short line (shared/_magpie_says): in a speech bubble, or under a few words on label-maker tape.
  def magpie_says(text, action: nil, path: nil, css: nil, tape: nil)
    render "shared/magpie_says", text:, action:, path:, css:, tape:
  end

  # The ring's segments (Items::Health groups): stroke lengths on a circle of radius `r`, with a small gap between them.
  RING_TONES = { "healthy" => "stroke-accent", "low" => "stroke-warning", "out" => "stroke-danger", "no_min" => "stroke-line-strong" }.freeze
  RING_DOTS = { "healthy" => "bg-accent", "low" => "bg-warning", "out" => "bg-danger", "no_min" => "bg-line-strong" }.freeze

  def health_ring_segments(health, r: 44, gap: 3)
    circumference = 2 * Math::PI * r
    shown = Items::Health::GROUPS.keys.select { |g| health.counts[g].positive? }
    offset = 0.0
    shown.map do |group|
      length = circumference * health.counts[group] / health.total
      drawn = shown.size > 1 ? [ length - gap, 0.5 ].max : length
      segment = { group:, tone: RING_TONES[group], dash: "#{drawn.round(2)} #{circumference.round(2)}", offset: (-offset).round(2) }
      offset += length
      segment
    end
  end

  def health_percent(health) = health.healthy_percent

  private

  # Finding an item is Search, already in the sidebar and the More sheet.
  def available_home_jobs
    @available_home_jobs ||= [ count_job, move_job, receive_job, use_job, write_off_job, update_job ].compact
  end

  def count_job
    continuing = @counting&.dig(:continue)
    path = if continuing then stock_count_path(continuing)
    elsif can?("counts.manage") then new_stock_count_path
    elsif can?("counts.perform") then stock_counts_path
    end
    return unless path
    # Without counts.manage there's nothing to start, only counts a manager started (none just now).
    return HomeJob.new("count", "Count", can?("counts.manage") ? "What's on the shelf" : "Nothing to count right now", "clipboard-check", path, nil) unless continuing
    badge = "Due today" if continuing.due_on && continuing.due_on <= current_organization.zone.today
    HomeJob.new("count", "Continue counting", continuing.name, "clipboard-check", path, badge)
  end

  def move_job = (HomeJob.new("move", "Move", "To another place", "arrow-right-left", new_transfer_path, nil) if can?("stock.move"))

  def receive_job
    HomeJob.new("receive", "Receive", "A delivery came in", "truck", deliveries_path, nil) if Crew::Jobs.available?("deliveries", current_membership)
  end

  def use_job
    return unless can?("stock.adjust")
    profile = current_organization.preset.use_profile
    HomeJob.new("use", profile[:label], "Took some out", "minus", usage_path, nil)
  end

  def write_off_job
    return unless can?("stock.adjust")
    profile = current_organization.preset.write_off_profile
    HomeJob.new("waste", profile[:label], profile[:hint], "trash", waste_path, nil)
  end

  def update_job = (HomeJob.new("update", "Update stock", "Set or change a quantity", "plus", new_adjustment_path, nil) if can?("stock.adjust"))
end
