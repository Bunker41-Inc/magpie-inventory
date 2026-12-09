# Dealing with what Needs attention lists (ADR-079): one alert, or a whole group of them (Alerts::Groups).
class AlertsController < ApplicationController
  # Dismissed until it gets worse or happens again (Alerts::Evaluator), recording who.
  def dismiss
    authorize!("items.manage")
    alert = current_organization.alerts.open.visible_to(current_membership).find(params[:id])
    alert.update!(status: "dismissed", dismissed_by: current_user, dismissed_at: Time.current)
    redirect_to notifications_path(tab: "attention", group: params[:group].presence),
                notice: "Dismissed. It comes back if it gets worse or happens again.", status: :see_other
  end

  def dismiss_all
    authorize!("items.manage")
    group = groups.find(params[:group]) or return redirect_to(notifications_path(tab: "attention"), alert: "Those alerts have all cleared.", status: :see_other)
    count = groups.dismiss!(group, by: current_user)
    AuditEvent.record("alerts.dismissed", data: { group: group.key, title: group.title, count: })
    redirect_to notifications_path(tab: "attention"),
                notice: "#{helpers.pluralize(helpers.number_with_delimiter(count), 'alert')} dismissed. Each comes back if it gets worse or happens again.",
                status: :see_other
  end

  # Order these: a group of low and out of stock alerts drafted as purchase orders for their vendor, as What to reorder
  # drafts them (Purchasing::ReorderSuggestions: one per delivery place, after what's on order and what can be moved).
  def order
    raise Authorization::NotAuthorized unless current_organization.feature?("purchasing")
    authorize!("purchasing.manage")
    group = groups.find(params[:group])
    unless group&.stock? && group.vendor
      return redirect_to(notifications_path(tab: "attention"), alert: "Those alerts have all cleared.", status: :see_other)
    end
    reorder = Purchasing::ReorderSuggestions.new(current_organization, membership: current_membership, item_ids: groups.item_ids(group))
    keys = reorder.call.select { |s| s.vendor&.id == group.vendor.id }.map(&:key)
    pos = keys.any? ? reorder.create_drafts!(actor: current_membership, keys:) : []
    if pos.empty?
      redirect_to notifications_path(tab: "attention", group: group.key), alert: "Nothing to order: moving stock or orders already cover it.", status: :see_other
    else
      lines = pos.sum { |po| po.lines.size }
      redirect_to(pos.one? ? purchase_order_path(pos.first) : purchase_orders_path(status: "draft"),
                  notice: "#{pos.size} draft #{'order'.pluralize(pos.size)} for #{group.vendor.name}, with #{helpers.pluralize(lines, 'line')}. " \
                          "Their alerts clear as the orders cover them.",
                  status: :see_other)
    end
  end

  private

  def groups = @groups ||= Alerts::Groups.new(current_organization, membership: current_membership)
end
