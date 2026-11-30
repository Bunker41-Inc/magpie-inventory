class Users::UnlocksController < Devise::UnlocksController
  layout "auth"
  rate_limit to: 5, within: 10.minutes, only: :create, with: -> { redirect_to new_user_session_path, alert: "Too many requests. Please try again later." }
end
