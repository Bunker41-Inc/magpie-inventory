# Joining with an invite link someone shared (ADR-077): signed in, one button; otherwise a new account. Unlike an
# emailed invitation, the link doesn't prove the address, so a new account confirms its email as any sign-up does.
class InviteLinkJoinsController < ApplicationController
  skip_before_action :authenticate_user!
  layout "auth"
  rate_limit to: 20, within: 10.minutes, only: :create
  not_in_demo # ADR-035, ADR-046: shared logins don't join anyone's organization

  before_action :set_link

  def show
    return render(:unavailable, status: :gone) if @link.unavailable_reason
    @membership = current_user && @link.organization.memberships.find_by(user: current_user)
    # Signing in from here comes back here.
    store_location_for(:user, request.fullpath) unless user_signed_in?
    @user = User.new
  end

  def create
    return render(:unavailable, status: :gone) if @link.unavailable_reason
    user = current_user || new_account or return
    membership = nil
    ActiveRecord::Base.transaction do
      user.save! if user.new_record?
      membership = @link.join!(user)
    end
    sign_in(user) unless user_signed_in?
    AuditEvent.record("membership.joined", organization: @link.organization, user:, auditable: membership, data: { invite_link_id: @link.id })
    redirect_to organization_root_path(@link.organization), notice: "Welcome to #{@link.organization.name}!", status: :see_other
  rescue InviteLink::Unavailable => e
    redirect_to join_path(params[:token]), alert: e.message, status: :see_other
  rescue ActiveRecord::RecordInvalid
    @user = user
    render :show, status: :unprocessable_content
  end

  private

  def set_link
    @link = InviteLink.for_token(params[:token])
    render :invalid, status: :not_found unless @link
  end

  # A new account from the form; someone who already has one signs in first and comes back.
  def new_account
    attrs = params.expect(user: %i[name email password password_confirmation])
    if User.exists?(email: attrs[:email].to_s.strip.downcase)
      store_location_for(:user, join_path(params[:token]))
      redirect_to new_user_session_path, alert: "You already have an account with that email. Sign in, and you'll come back here to join.", status: :see_other
      return nil
    end
    user = User.new(attrs)
    user.accept_current_terms
    user
  end
end
