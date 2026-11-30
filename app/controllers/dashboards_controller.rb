class DashboardsController < ApplicationController
  STALE_DAYS = Counts::Freshness::STALE_DAYS
  ATTENTION_LIMIT = 6

  def show
    return crew_today if crew_screens?
    items = current_organization.items.active
    @health = Items::Health.new(current_organization, membership: current_membership)
    levels = @health.levels
    @stats = {
      items: @health.total,
      low: @health.counts["low"],
      out: @health.counts["out"],
      locations: current_organization.locations.active.count
    }
    @stats[:value] = items.where.not(cost: nil).sum("quantity_on_hand * cost") if can?("stock.view_cost")
    @attention = attention(items, levels)
    @activity = current_organization.stock_transactions.recent.includes(:user, stock_movements: %i[item location]).limit(8)
    @recent = current_organization.items.active.joins(:recent_views).where(recent_views: { user_id: current_user.id })
                                  .order("recent_views.viewed_at DESC").limit(6)
    @favorites = current_organization.items.active.joins(:favorites).where(favorites: { user_id: current_user.id }).order(:name).limit(6)
    @counting = counting_summary
    @checklist = getting_started_checklist
  end

  private

  # Crew screens: today's counts, the big everyday actions, stock to use first
  # and today's waste (Crew::Today), instead of numbers and reports.
  def crew_today
    @today = Crew::Today.new(organization: current_organization, membership: current_membership)
    render :crew
  end

  Attention = Data.define(:item, :location, :on_hand, :min, :state)

  # Furthest below a minimum first: organization-wide and per location (ADR-025).
  def attention(items, levels)
    org = items.low_stock.order(Arel.sql("quantity_on_hand - min_quantity"), :name).limit(ATTENTION_LIMIT)
                .map { |i| Attention.new(i, nil, i.quantity_on_hand, i.min_quantity, i.stock_state) }
    at = levels.below_minimum.with_on_hand.includes(:item, :location)
               .order(Arel.sql("(#{ReorderLevel::ON_HAND_SQL}) - reorder_levels.min_quantity")).limit(ATTENTION_LIMIT)
               .map { |l| Attention.new(l.item, l.location, l.on_hand, l.min_quantity, l.stock_state) }
    (org + at).sort_by { |a| [ a.on_hand - a.min, a.item.name ] }.first(ATTENTION_LIMIT)
  end

  # Counting comes first: what's being counted now, what's waiting for review,
  # what's scheduled next and how the last count went.
  def counting_summary
    return nil unless %w[counts.perform counts.manage counts.approve].any? { |p| can?(p) }
    counts = current_organization.stock_counts.visible_to(current_membership)
    active = counts.where(status: %w[in_progress in_review]).recent.limit(4).to_a
    {
      any: counts.exists?,
      active:,
      continue: active.find { |c| c.in_progress? && c.counter?(current_membership) },
      last_completed: (last = counts.where(status: "completed").order(completed_at: :desc).includes(:completed_by).first),
      # Only once something has been counted; before that everything is "never counted".
      freshness: (Counts::Freshness.new(current_organization, membership: current_membership) if last),
      stale_days: STALE_DAYS,
      next_scheduled: (current_organization.count_templates.where(active: true).order(:next_run_on).first if can?("counts.manage"))
    }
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
