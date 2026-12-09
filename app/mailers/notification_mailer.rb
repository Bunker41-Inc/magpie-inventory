class NotificationMailer < ApplicationMailer
  def single
    @notification = params[:notification]
    @url = tenant_url(@notification.organization, @notification.url_path)
    mail to: @notification.user.email, subject: "#{@notification.title} · #{@notification.organization.name}"
  end

  HEADINGS = { "daily" => "today's summary", "weekly" => "this week's summary", "monthly" => "this month's summary" }.freeze

  helper_method :tenant_link

  def digest
    @user, @organization, @notifications = params[:user], params[:organization], params[:notifications]
    @lines = Notifications.digest_lines(@notifications)
    @heading = HEADINGS.fetch(params[:frequency].to_s, HEADINGS["daily"])
    @url = tenant_url(@organization, "/notifications")
    period = { "weekly" => "weekly ", "monthly" => "monthly " }[params[:frequency].to_s]
    mail to: @user.email, subject: "Your #{period}#{Brand.name} summary for #{@organization.name}"
  end

  private

  def tenant_link(path) = tenant_url(@organization, path)

  def recipient = params[:user] || params[:notification]&.user
  def recipient_organization = params[:organization] || params[:notification]&.organization

  def tenant_url(organization, path)
    options = Rails.application.config.action_mailer.default_url_options || {}
    base = "#{options[:protocol] || 'https'}://#{options[:host]}#{":#{options[:port]}" if options[:port]}"
    "#{base}#{TenantPath.prefix(organization)}#{path.presence || '/'}"
  end
end
