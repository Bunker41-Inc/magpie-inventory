# Skipping a step of Home's setup checklist (Dashboard::SetupSteps): for the whole organization, by someone who can do it.
class SetupStepsController < ApplicationController
  PERMISSIONS = { "places" => %w[locations.manage], "items" => %w[items.manage], "invite" => %w[members.manage],
                  "labels" => %w[locations.manage items.manage] }.freeze

  def skip
    step = params[:step]
    raise Authorization::NotAuthorized unless PERMISSIONS.fetch(step).any? { |permission| can?(permission) }
    Dashboard::SetupSteps.skip(current_organization, step)
    respond_to do |format|
      format.turbo_stream do
        steps = Dashboard::SetupSteps.new(organization: current_organization, membership: current_membership, routes: helpers).steps
        render turbo_stream: steps ? turbo_stream.replace("setup-steps", partial: "dashboards/setup_steps", locals: { steps: }) : turbo_stream.remove("setup-steps")
      end
      format.html { redirect_to dashboard_path, status: :see_other }
    end
  end
end
