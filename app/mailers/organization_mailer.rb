class OrganizationMailer < ApplicationMailer
  def deletion_scheduled
    @organization, @user = params[:organization], params[:user]
    host_options = Rails.application.config.action_mailer.default_url_options || {}
    @url = "#{host_options[:protocol] || 'https'}://#{host_options[:host]}#{":#{host_options[:port]}" if host_options[:port]}#{TenantPath.prefix(@organization)}/exports"
    mail to: @user.email, subject: "#{@organization.name} will be deleted on #{@organization.deletion_scheduled_at.in_time_zone.to_date.to_fs(:long)}"
  end
end
