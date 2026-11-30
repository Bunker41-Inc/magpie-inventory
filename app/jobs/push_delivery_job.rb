# Placeholder transport boundary for APNs/FCM. Not invoked unless push
# credentials are configured (Alerts::Push.configured?). Real delivery needs
# the provider HTTP/2 (APNs) / HTTP v1 (FCM) clients, which aren't built yet.
class PushDeliveryJob < ApplicationJob
  queue_as :default

  def perform(notification)
    Rails.logger.info("[push] would deliver notification #{notification.id} to #{PushDevice.where(user: notification.user, organization: notification.organization).count} device(s)")
  end
end
