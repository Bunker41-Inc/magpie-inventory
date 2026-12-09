class NotificationsController < ApplicationController
  def index
    @tab = params[:tab].presence_in(%w[mine attention]) || "mine"
    @notifications = Paginator.new(current_organization.notifications.where(user: current_user).recent, page: (params[:page] if @tab == "mine"))
    # Most serious first, then newest; the real number, a page at a time.
    alerts = current_organization.alerts.open.order(Arel.sql("CASE alerts.severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END"), triggered_at: :desc)
    if current_membership.restricted_to_locations?
      # Location minimums (ADR-025) carry their location in data.
      visible = current_membership.visible_locations.pluck(:id)
      alerts = alerts.to_a.reject do |a|
        (a.subject.is_a?(Location) && !current_membership.location_permitted?(a.subject)) || (a.data["location_id"] && !visible.include?(a.data["location_id"]))
      end
      @alert_count = alerts.size
      @alert_kinds = alerts.map(&:kind).tally
    else
      @alert_count = alerts.count
      @alert_kinds = alerts.reorder(nil).group(:kind).count
    end
    @alerts = Paginator.new(alerts, page: (params[:page] if @tab == "attention"), per: 50)
  end

  def update
    notification = current_organization.notifications.where(user: current_user).find(params[:id])
    notification.update!(read_at: Time.current)
    redirect_to "#{TenantPath.prefix(current_organization)}#{notification.url_path.presence || '/notifications'}", status: :see_other
  end

  def read_all
    current_organization.notifications.where(user: current_user, read_at: nil).update_all(read_at: Time.current)
    redirect_to notifications_path, notice: "All caught up.", status: :see_other
  end
end
