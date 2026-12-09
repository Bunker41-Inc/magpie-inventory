# Feedback from inside the app (ADR-037), to the support address. Replying
# answers the person who sent it.
class FeedbackMailer < ApplicationMailer
  def feedback
    @user, @organization, @role = params[:user], params[:organization], params[:role]
    @message, @app, @device = params[:message], params[:app], params[:device]
    @page_url = absolute_url(params[:page]) if params[:page]
    @sent_at = Time.current # in the sender's zone (ApplicationMailer), named beside it
    subject = "Feedback from #{@user.name}#{" at #{@organization.name}" if @organization}"
    mail to: Brand.support_email, reply_to: @user.email, subject: subject.squish.truncate(150)
  end

  private

  def absolute_url(path)
    options = Rails.application.config.action_mailer.default_url_options || {}
    "#{options[:protocol] || 'https'}://#{options[:host]}#{":#{options[:port]}" if options[:port]}#{path}"
  end
end
