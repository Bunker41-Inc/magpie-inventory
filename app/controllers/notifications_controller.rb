class NotificationsController < ApplicationController
  def index
    @tab = params[:tab].presence_in(%w[mine attention]) || "mine"
    @notifications = Paginator.new(current_organization.notifications.where(user: current_user).recent, page: (params[:page] if @tab == "mine"))
    # Needs attention is grouped by kind, and stock by vendor (Alerts::Groups, ADR-079): the real number, each group's
    # count, and what can be done to a whole group. Opening one lists its alerts, a page at a time.
    @groups = Alerts::Groups.new(current_organization, membership: current_membership)
    @alert_count = @tab == "attention" ? @groups.total : @groups.scope.count
    return unless @tab == "attention"

    @alert_kinds = @groups.kinds
    today = Time.current.beginning_of_day
    if params[:cleared].present?
      @cleared = Paginator.new(@groups.cleared(today).includes(:dismissed_by).order(resolved_at: :desc, id: :desc), page: params[:page], per: 50)
    elsif (@group = @groups.find(params[:group]))
      @alerts = Paginator.new(@groups.alerts(@group), page: params[:page], per: 50)
      @moves = @groups.moves(@group) if can?("stock.move")
    else
      @cleared_today = @groups.cleared(today).group(:resolution).count
      @moves_by_vendor = can?("stock.move") ? @groups.moves_by_vendor : {}
    end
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
