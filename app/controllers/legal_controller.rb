# The Terms of Service and Privacy Policy (ADR-037). In a browser they're part
# of the public site, where there is one (PublicSite); the native apps show them
# in their plainer layout.
class LegalController < ApplicationController
  skip_before_action :authenticate_user!
  layout -> { native_app? || !PublicSite.enabled? ? "auth" : "marketing" }

  def show
    @page = params[:page]
  end
end
