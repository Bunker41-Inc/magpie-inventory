class ApplicationMailer < ActionMailer::Base
  default from: -> { Brand.mailer_from }
  layout "mailer"

  around_action :use_time_zone

  private

  # Times in an email follow the person it's for, as on their screens (DisplayZone): their own zone, else their
  # organization's, else UTC. Mailers whose params name them differently say who that is.
  def use_time_zone(&) = DisplayZone.use(user: recipient, organization: recipient_organization, &)
  def recipient = params&.[](:user)
  def recipient_organization = params&.[](:organization)
end
