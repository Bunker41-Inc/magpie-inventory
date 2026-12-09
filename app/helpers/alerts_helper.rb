# Needs attention, grouped (Alerts::Groups, ADR-079).
module AlertsHelper
  GROUP_ICONS = { "stock" => "package", "expired" => "calendar", "expiring" => "calendar", "maintenance_due" => "wrench",
                  "checkout_overdue" => "log-out", "count_overdue" => "clipboard-check", "count_review" => "clipboard-check" }.freeze
  GROUP_TONES = { "critical" => "bg-danger-soft text-danger", "warning" => "bg-warning-soft text-warning", "info" => "bg-info-soft text-info" }.freeze

  def alert_group_icon(group) = GROUP_ICONS.fetch(group.kind, "alert")
  def alert_group_tone(group) = GROUP_TONES.fetch(group.severity)

  # "41 out of stock · oldest 3 weeks ago".
  def alert_group_detail(group)
    parts = []
    parts << "#{number_with_delimiter(group.out)} out of stock" if group.stock? && group.out.positive?
    parts << "#{group.count == 1 ? 'since' : 'oldest'} #{time_ago_in_words(group.oldest)} ago" if group.oldest
    parts.join(" · ").upcase_first
  end

  # Shortfalls the moves cover, as What to reorder counts them.
  def moves_covering(moves) = moves.map { |move| [ move.item.id, move.to.id ] }.uniq.size

  # How many cleared for each reason, in a phrase that follows a number.
  CLEARED = {
    "restocked" => "back above the minimum", "on_order" => "covered by an order", "no_minimum" => "with no minimum now",
    "archived" => "archived", "used_up" => "lots used up or thrown out", "maintained" => "maintained", "not_in_stock" => "no longer in stock",
    "returned" => "returned", "lost" => "recorded as lost", "undone" => "check-outs undone", "rescheduled" => "with a new date",
    "finished" => "counts finished", "reviewed" => "counts reviewed", "cleared" => "no longer apply"
  }.freeze

  # "8 back above the minimum · 3 covered by an order".
  def cleared_breakdown(by_reason)
    by_reason.sort_by { |reason, n| [ -n, reason.to_s ] }.map { |reason, n| "#{number_with_delimiter(n)} #{CLEARED.fetch(reason.to_s, CLEARED['cleared'])}" }.join(" · ")
  end
end
