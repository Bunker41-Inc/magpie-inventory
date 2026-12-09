# Tells an owner each time Magpie support opens their organization (ADR-029).
class SupportMailer < ApplicationMailer
  def session_started
    @session, @owner = params[:session], params[:owner]
    @organization, @grant = @session.organization, @session.grant
    host_options = Rails.application.config.action_mailer.default_url_options || {}
    @url = "#{host_options[:protocol] || 'https'}://#{host_options[:host]}#{":#{host_options[:port]}" if host_options[:port]}#{TenantPath.prefix(@organization)}/settings/support_access"
    mail to: @owner.email, subject: "#{Brand.name} support opened #{@organization.name}"
  end

  private

  def recipient = params[:owner]
  def recipient_organization = params[:session].organization
end
