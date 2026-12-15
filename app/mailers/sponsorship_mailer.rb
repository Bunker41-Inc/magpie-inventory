# An organization's sponsorship inquiry from /sponsors (ADR-097), to the support address. Replying answers the person
# who sent it. Nothing is sent to the address they typed: a public form mustn't be a way to email strangers.
class SponsorshipMailer < ApplicationMailer
  def inquiry
    @inquiry = SponsorshipInquiry.new(params[:inquiry])
    @sent_at = Time.current
    subject = "Sponsorship inquiry from #{@inquiry.organization}: #{@inquiry.level_name}"
    mail to: Brand.support_email, reply_to: email_address_with_name(@inquiry.email, @inquiry.name), subject: subject.squish.truncate(150)
  end
end
