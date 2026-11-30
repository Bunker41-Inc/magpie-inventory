# "Send feedback" for anyone signed in (ADR-037): emailed to the support
# address with the page they were on and their device, and a reply goes
# straight back to them. Inside an organization it says which one.
class FeedbacksController < ApplicationController
  not_in_demo # ADR-035: the demo site sends no email
  layout -> { current_organization ? "application" : "auth" }
  helper_method :return_path
  rate_limit to: 5, within: 1.hour, by: -> { current_user.id }, only: :create,
             with: -> { redirect_to new_feedback_path, alert: "That's a lot of feedback in an hour. Try again later, or email #{Brand.support_email}.", status: :see_other }

  def new
    @feedback = Feedback.new(page: url_from(params[:from]))
  end

  def create
    @feedback = Feedback.new(params.expect(feedback: %i[message page]))
    @feedback.page = url_from(@feedback.page) # only a page on this site, never an address elsewhere
    return render(:new, status: :unprocessable_content) unless @feedback.valid?

    FeedbackMailer.with(
      user: current_user, organization: current_organization, role: current_membership&.role&.name,
      message: @feedback.message.strip, page: @feedback.page,
      app: native_app? ? "#{Brand.name} app" : "Browser", device: request.user_agent.to_s.first(300)
    ).feedback.deliver_later
    redirect_to return_path, notice: "Thanks, your feedback was sent.", status: :see_other
  end

  private

  # Back to the page feedback was sent from: only ever a page on this site.
  def return_path = url_from(@feedback&.page) || back_path
end
