module ApplicationCable
  # WebSocket connections are tied to the signed-in user (same Devise/Warden
  # session as HTTP). Connections without a valid, unrevoked session are refused.
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private

    def find_verified_user
      user = env["warden"]&.user(:user)
      reject_unauthorized_connection unless user.is_a?(User)
      user
    end
  end
end
