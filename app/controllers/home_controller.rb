class HomeController < ApplicationController
  skip_before_action :authenticate_user!
  # The native apps show /beta in their plainer layout: the public site's header is for browsers.
  layout -> { action_name.in?(%w[show industry features compare]) || action_name == "beta" && !native_app? ? "marketing" : "auth" }

  def show
    return redirect_to(home_path_for(current_user)) if user_signed_in?
    redirect_to new_user_session_path if Demo.enabled? # the demo site starts at its business picker (ADR-035)
  end

  # A page for one kind of business (Marketing::INDUSTRIES, ADR-036).
  def industry
    @industry = Marketing.find(params[:industry]) or raise ActionController::RoutingError, "Not found"
  end

  # Every feature (Marketing::FEATURE_GROUPS) and the comparison with Sortly and Trakr (ADR-036).
  def features; end
  def compare; end

  # What the free beta means (ADR-037); routed only with BETA=1.
  def beta; end

  def sitemap
    expires_in 1.hour, public: true
  end

  # The demo site (ADR-035) asks not to be indexed; the real site points at its sitemap.
  def robots
    expires_in 1.hour, public: true
    body = Demo.enabled? ? "User-agent: *\nDisallow: /\n" : "User-agent: *\nAllow: /\nSitemap: #{sitemap_url}\n"
    render plain: body
  end

  # Cached by the service worker at install; must not contain personal data.
  def offline
    render :offline
  end

  DESTINATIONS = { "home" => "/", "items" => "/items", "counts" => "/counts", "locations" => "/locations",
                   "scan" => "/scan", "activity" => "/activity", "search" => "/search", "more" => "/more",
                   "waste" => "/waste", "deliveries" => "/deliveries", "use" => "/use", "restock" => "/restock" }.freeze

  # Opens a screen in the organization the person last used: the home-screen
  # Scan shortcut (manifest.json) and the native apps' tabs. Signed out, it
  # comes back here after signing in.
  def go
    unless user_signed_in?
      store_location_for(:user, request.fullpath)
      return redirect_to(new_user_session_path)
    end
    root = home_path_for(current_user)
    return redirect_to(root) unless root.start_with?("/o/")
    redirect_to root.chomp("/") + DESTINATIONS.fetch(params[:destination])
  end
end
