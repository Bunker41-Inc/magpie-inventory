# Check-ins for new organizations, nudges about invitations, and the team's morning summary (ADR-098). Replies go
# to the support address, where a person reads them. Each check-in says why it came and links to turning them off,
# and mail apps get the same link as a one-click unsubscribe (RFC 8058).
class CheckInMailer < ApplicationMailer
  helper_method :tenant_link

  def items = check_in("Getting your items into #{Brand.name}")

  def first_count
    @item_count = params[:organization].items.count
    check_in("Ready for your first count?")
  end

  def quiet = check_in("Did #{Brand.name} fit what you needed?")

  def import
    @import = params[:import]
    check_in(@import.status == "failed" ? "Your import of #{@import.filename} stopped" : "Your import of #{@import.filename} isn't finished")
  end

  def invitations_expired
    @invitations = params[:invitations]
    org = params[:organization].name
    check_in(@invitations.one? ? "#{@invitations.first.email} didn't join #{org}" : "#{@invitations.size} invitations to #{org} ran out")
  end

  # To the person invited, who may not have an account: nothing to turn off, as it's the only reminder.
  def invitation_reminder
    @invitation, @organization = params[:invitation], params[:organization]
    @url = invitation_acceptance_url(params[:token])
    mail to: @invitation.email, subject: "Reminder: #{@invitation.invited_by.name} invited you to #{@organization.name} on #{Brand.name}"
  end

  def summary
    @summary = params[:summary]
    @rows, @new_rows = @summary.rows, @summary.new_rows
    mail to: Brand.support_email,
         subject: "#{Brand.name} signups: #{@new_rows.size} new, #{@rows.size} in their first month, #{@summary.sent.size} #{'check-in'.pluralize(@summary.sent.size)} sent"
  end

  private

  def check_in(subject)
    @user, @organization, @signature = params[:user], params[:organization], CheckIns.signature
    @off_url = check_in_emails_url(token: CheckIns.off_token(@user))
    headers["List-Unsubscribe"] = "<#{@off_url}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
    mail to: email_address_with_name(@user.email, @user.name), reply_to: Brand.support_email, subject:
  end

  def tenant_link(path) = "#{root_url.chomp('/')}#{TenantPath.prefix(@organization)}#{path}"
end
