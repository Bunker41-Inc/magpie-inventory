# Server-side permission checks. Views use can? only to decide what to show;
# every controller action that changes or reveals protected data calls
# authorize! (and domain operations check again).
module Authorizes
  extend ActiveSupport::Concern

  included do
    helper_method :can?
    rescue_from Authorization::NotAuthorized, with: :render_forbidden
  end

  private

  def can?(permission, location: nil)
    current_membership&.can?(permission, location:) || false
  end

  def authorize!(permission, location: nil)
    raise Authorization::NotAuthorized unless can?(permission, location:)
  end

  def render_forbidden(exception = nil)
    message = exception&.message.presence || "You don't have permission to do that"
    respond_to do |format|
      format.html do
        if request.get? || request.head?
          render "errors/forbidden", status: :forbidden, locals: { message: }
        else
          redirect_back fallback_location: (current_organization ? dashboard_path : root_path), alert: message, status: :see_other
        end
      end
      format.turbo_stream { render turbo_stream: turbo_stream.replace("flash", partial: "shared/flash", locals: { alert: message }), status: :forbidden }
      format.json { render json: { error: { code: "forbidden", message: } }, status: :forbidden }
      format.any { head :forbidden }
    end
  end
end
