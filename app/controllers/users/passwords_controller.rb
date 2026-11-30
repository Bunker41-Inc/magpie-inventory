class Users::PasswordsController < Devise::PasswordsController
  not_in_demo :new, :create # ADR-035: shared logins
  layout "auth"
  rate_limit to: 5, within: 10.minutes, only: :create, with: -> { redirect_to new_user_session_path, alert: "Too many requests. Please try again later." }
end
