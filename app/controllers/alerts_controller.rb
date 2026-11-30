class AlertsController < ApplicationController
  def dismiss
    authorize!("items.manage")
    alert = current_organization.alerts.open.find(params[:id])
    alert.update!(status: "dismissed", dismissed_by: current_user, resolved_at: Time.current)
    redirect_to notifications_path(tab: "attention"), notice: "Dismissed.", status: :see_other
  end
end
