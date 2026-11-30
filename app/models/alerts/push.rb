module Alerts
  # Native push delivery. Requires APNs/FCM credentials (see docs/DEPLOYMENT.md);
  # without them push is skipped and only in-app/email are used. Delivery is
  # not verified in this repository (no credentials or devices).
  module Push
    module_function

    def configured?
      Rails.application.credentials.dig(:push, :apns_key).present? || Rails.application.credentials.dig(:push, :fcm_service_account).present?
    end

    def deliver(notification)
      return unless configured?
      PushDeliveryJob.perform_later(notification)
    end
  end
end
