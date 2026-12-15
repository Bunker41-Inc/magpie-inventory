# The founding sponsorship program (ADR-097): the page, its inquiry form, and the page that says it was sent. Only on
# the public site (PublicSite). The form is emailed to the support address; there's no payment here.
#
# Spam: a field people can't see (bots fill it in), a signed time the form was shown (sent within MIN_SECONDS, it's
# a bot; over a day old, it's sent again), and a limit per address. Bots are told it was sent, so they don't adapt.
class SponsorsController < ApplicationController
  skip_before_action :authenticate_user!
  layout "marketing"

  MIN_SECONDS = 3
  TRAP = :fax_number # the field people can't see
  rate_limit to: 5, within: 1.hour, only: :create,
             with: -> { redirect_to sponsors_path(anchor: "inquiry"), alert: "That's a lot of inquiries from one place in an hour. Try again later, or email #{Brand.support_email}.", status: :see_other }

  def show
    @inquiry = SponsorshipInquiry.new(level: (params[:level] if Sponsorship::LEVELS.key?(params[:level])))
    @form_token = form_token
  end

  def create
    started_at = form_verifier.verified(params[:form_token].to_s, purpose: :sponsorship_form)
    return redirect_to(sponsors_thanks_path, status: :see_other) if bot?(started_at)

    @inquiry = SponsorshipInquiry.new(params.expect(sponsorship_inquiry: [ :name, :organization, :email, :job_title, :website, :level, :message, interests: [] ]))
    # Shown for over a day (or the page was changed): checked again, with a new time that doesn't make them wait.
    @form_token = started_at ? params[:form_token] : form_token(MIN_SECONDS.seconds.ago)
    @inquiry.errors.add(:base, "This form was open for over a day. Check your answers and send it again.") unless started_at
    return render(:show, status: :unprocessable_content) unless started_at && @inquiry.valid?

    SponsorshipMailer.with(inquiry: @inquiry.attributes).inquiry.deliver_later
    redirect_to sponsors_thanks_path, status: :see_other
  end

  def thanks; end

  private

  def form_verifier = Rails.application.message_verifier(:sponsorship_form)
  def form_token(at = Time.current) = form_verifier.generate(at.to_f, purpose: :sponsorship_form, expires_in: 1.day)

  # The hidden field filled in, or sent sooner than a person could.
  def bot?(started_at)
    params.dig(:sponsorship_inquiry, TRAP).present? || (started_at && Time.current.to_f - started_at < MIN_SECONDS)
  end
end
