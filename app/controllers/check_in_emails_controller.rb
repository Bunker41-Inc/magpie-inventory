# Turning check-in emails off, or back on, from the link in one (ADR-098), without signing in. Mail apps' one-click
# unsubscribe posts here too (RFC 8058), with no form token: the signed link is what says whose emails these are.
class CheckInEmailsController < ApplicationController
  skip_before_action :authenticate_user!
  skip_forgery_protection only: :update
  layout "auth"

  before_action :find_user

  def show; end

  # Off, unless the button asked for them back on.
  def update
    on = params[:on] == "1"
    CheckIns.choose!(@user, on)
    redirect_to check_in_emails_path(params[:token]), status: :see_other,
                notice: on ? "They're back on." : "Done: you won't get these emails any more."
  end

  private

  def find_user
    @user = CheckIns.user_for(params[:token])
    render :invalid, status: :not_found unless @user
  end
end
