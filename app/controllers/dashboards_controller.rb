class DashboardsController < ApplicationController
  def show
    return crew_today if crew_screens?
    items = current_organization.items.active
    @health = Items::Health.new(current_organization, membership: current_membership)
    @stats = {
      items: @health.total,
      low: @health.counts["low"],
      out: @health.counts["out"],
      locations: current_organization.locations.active.count
    }
    @stats[:value] = items.where.not(cost: nil).sum("quantity_on_hand * cost") if can?("stock.view_cost")
    @counting = counting_summary
    # One list of what's waiting on this person, with how long it has waited (ADR-060). The rest of what Home used to
    # show lives where it belongs: freshness and the last count on Counts, activity on Activity, favorites on Items.
    @needs = Dashboard::NeedsYou.new(organization: current_organization, membership: current_membership, health: @health, routes: helpers)
    @checklist = getting_started_checklist
  end

  private

  # Crew screens: today's counts, the big everyday actions, stock to use first
  # and today's waste (Crew::Today), instead of numbers and reports.
  def crew_today
    @today = Crew::Today.new(organization: current_organization, membership: current_membership)
    render :crew
  end

  # Whether there's been a count yet (the first-run card), and the count this person can carry on with (the Count
  # button): the most recently started one they're counting.
  def counting_summary
    return nil unless %w[counts.perform counts.manage counts.approve].any? { |p| can?(p) }
    counts = current_organization.stock_counts.visible_to(current_membership)
    { any: counts.exists?, continue: counts.where(status: "in_progress").recent.limit(10).find { |c| c.counter?(current_membership) } }
  end

  # Until the first count is done, the dashboard leads with starting one.
  def getting_started_checklist
    steps = [
      { label: "Start your first count", done: current_organization.stock_counts.exists?, path: (new_stock_count_path if can?("counts.manage")) },
      { label: "Review it and update stock", done: current_organization.stock_counts.where(status: "completed").exists?, path: stock_counts_path },
      { label: "Schedule regular counts", done: current_organization.count_templates.exists?, path: (new_count_template_path if can?("counts.manage")) },
      { label: "Invite someone to help count", done: current_organization.memberships.count > 1, path: (can?("members.manage") ? new_settings_invitation_path : nil) }
    ]
    steps.all? { |s| s[:done] } ? nil : steps
  end
end
