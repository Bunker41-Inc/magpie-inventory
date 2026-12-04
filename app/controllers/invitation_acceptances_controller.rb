# Accepting an invitation. The token is single-use and expires; the invited
# email must match the signed-in account (or a new account is created).
class InvitationAcceptancesController < ApplicationController
  skip_before_action :authenticate_user!
  layout "auth"
  rate_limit to: 20, within: 10.minutes, only: :create
  not_in_demo # ADR-046: the demo account can't join anyone's organization

  def show
    @invitation = Invitation.find_pending_by_token(params[:token])
    return render(:invalid, status: :not_found) unless @invitation
    @user = User.new(email: @invitation.email) unless user_signed_in?
  end

  def create
    @invitation = Invitation.find_pending_by_token(params[:token])
    return render(:invalid, status: :not_found) unless @invitation

    if user_signed_in?
      unless current_user.email.casecmp?(@invitation.email)
        redirect_to invitation_acceptance_path(params[:token]), alert: "This invitation was sent to #{@invitation.email}. Sign in with that email to accept it." and return
      end
      user = current_user
      user.accept_current_terms
      user.save! if user.changed?
    else
      user = User.find_by(email: @invitation.email)
      if user
        redirect_to new_user_session_path, alert: "You already have an account. Sign in, then open the invitation link again." and return
      end
      user = User.new(params.expect(user: %i[name password password_confirmation]).merge(email: @invitation.email))
      user.skip_confirmation! # the invitation proved control of the email address
      user.accept_current_terms
      unless user.save
        @user = user
        render :show, status: :unprocessable_content and return
      end
      sign_in(user)
    end

    membership = @invitation.accept!(user)
    AuditEvent.record("membership.joined", organization: @invitation.organization, user:, auditable: membership)
    redirect_to organization_root_path(@invitation.organization), notice: "Welcome to #{@invitation.organization.name}!"
  end
end
