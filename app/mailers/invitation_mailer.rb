class InvitationMailer < ApplicationMailer
  def invite
    @invitation = params[:invitation]
    @url = invitation_acceptance_url(params[:token])
    mail to: @invitation.email, subject: "#{@invitation.invited_by.name} invited you to #{@invitation.organization.name} on #{Brand.name}"
  end

  private

  def recipient_organization = params[:invitation].organization
end
