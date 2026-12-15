class HomeController < ApplicationController
  skip_before_action :authenticate_user!
  # The native apps show /beta in their plainer layout: the public site's header is for browsers. Without the public
  # site (PublicSite) there's no header to link to, so /beta keeps the plain layout too.
  layout -> { action_name.in?(%w[show industry features compare alternative city canada count_app open_source open_source_compared]) || action_name == "beta" && !native_app? && PublicSite.enabled? ? "marketing" : "auth" }

  def show
    return redirect_to(home_path_for(current_user)) if user_signed_in?
    return redirect_to(new_user_session_path) if Demo.enabled? # the demo site starts at its business picker (ADR-035)
    # A copy without the public site opens on sign-in, or on sign-up until its first account exists.
    redirect_to(User.exists? ? new_user_session_path : new_user_registration_path) unless PublicSite.enabled?
  end

  # A page for one kind of business (Marketing::INDUSTRIES, ADR-036).
  def industry
    @industry = Marketing.find(params[:industry]) or raise ActionController::RoutingError, "Not found"
  end

  # Every feature (Marketing::FEATURE_GROUPS) and the comparison with Sortly and Trakr (ADR-036).
  def features; end
  def compare; end

  # One of them on its own page (Marketing::COMPETITORS, ADR-085).
  def alternative
    @competitor = Marketing.competitor(params[:competitor]) or raise ActionController::RoutingError, "Not found"
  end

  # A city's page (Marketing::CITIES, ADR-089).
  def city
    @city = Marketing.city(params[:city]) or raise ActionController::RoutingError, "Not found"
  end

  # The inventory count app and Canada (ADR-092): what people search before they know a product's name.
  def count_app; end
  def canada; end

  # Open source (ADR-043): what it means, here or on your own server, and the licence in plain words.
  def open_source; end
  def open_source_compared; end

  # What the free beta means (ADR-037); routed only with BETA=1.
  def beta; end

  def sitemap
    expires_in 1.hour, public: true
  end

  # What the product is and where everything is, for AI assistants (llmstxt.org, ADR-084); the full one adds every
  # feature and every guide.
  def llms
    expires_in 1.hour, public: true
    render formats: :text, content_type: "text/plain"
  end

  def llms_full
    expires_in 1.hour, public: true
    render formats: :text, content_type: "text/plain"
  end

  # The public site points search engines at its sitemap. The demo site (ADR-035) and copies without the public site
  # ask not to be indexed.
  def robots
    expires_in 1.hour, public: true
    body = PublicSite.enabled? && !Demo.enabled? ? "User-agent: *\nAllow: /\nSitemap: #{sitemap_url}\n" : "User-agent: *\nDisallow: /\n"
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
    path = root.chomp("/") + DESTINATIONS.fetch(params[:destination])
    # A Scan button (the iPhone app's Scan tab, the home-screen shortcut) opens the Scan page's camera at once (ADR-081).
    path += "?open=1" if params[:destination] == "scan" && params[:open].present?
    redirect_to path
  end
end
