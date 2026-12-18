class NotificationSettingsController < ApplicationController
  def show
    @membership = current_membership
  end

  def update
    if current_membership.support?
      return redirect_to(notification_settings_path, alert: "Support sessions don't get notifications, so there's nothing to save.", status: :see_other)
    end
    prefs = Notifications::KINDS.keys.to_h do |kind|
      [ kind, Array(params.dig(:channels, kind)) & Notifications::CHANNELS ]
    end
    prefs["email_frequency"] = params[:email_frequency].presence_in(%w[immediate daily weekly monthly]) || "immediate"
    current_membership.update!(notification_preferences: prefs)
    CheckIns.choose!(current_user, params[:check_ins] == "1") if CheckIns.enabled? && params[:check_ins_shown]
    redirect_to notification_settings_path, notice: "Notification settings saved."
  end
end
