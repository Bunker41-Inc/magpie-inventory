class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern, unless: -> { hotwire_native_app? }

  include NativeAppRecognition
  include RequestContext
  include TenantContext
  include Authorizes
  include Idempotency
  include FeatureGate
  include DemoSite
  include OfflineScreen
  include ItemPicking
  include PlaceChoosing
  include UndoOffer

  before_action :authenticate_user!, unless: :devise_controller?
  before_action :set_current_user
  # After authentication so a signed-out visit to /o/<slug>/… redirects to
  # sign-in instead of 404ing. Devise screens never resolve a tenant.
  before_action :set_current_organization, if: -> { tenant_path? && user_signed_in? && !devise_controller? }
  # Only once the organization is known: before it, a business whose people haven't picked their own zone saw UTC.
  around_action :use_time_zone
  # Error reports name who and where by id, never by name or email (ADR-037).
  before_action :set_error_context

  helper_method :native_app?, :back_path, :crew_screens?

  private

  # The simple store-staff screens (ADR-033). Presentation only: permissions
  # still decide what anyone can do or open.
  def crew_screens? = current_membership&.crew_screens? || false

  def set_current_user
    Current.user = current_user
    # The demo account's visitors can see its audit log, so their addresses aren't recorded (ADR-046).
    Current.ip_address = nil if current_user&.demo?
  end

  def set_error_context
    Rails.error.set_context(user_id: current_user&.id, organization_id: current_organization&.id)
  end

  def native_app? = hotwire_native_app?

  def back_path(fallback = nil)
    fallback || (current_organization ? dashboard_path : root_path)
  end

  # Back to the page that asked for a sign-in. Never to a file: Turbo ignores an answer that isn't a page, so the
  # sign-in form would seem to do nothing. A download goes to the list it's on, a photo or other file to Home.
  def after_sign_in_path_for(user)
    page = stored_location_for(user)&.sub(%r{/exports/[^/]+\z}, "/exports")
    page = nil if page&.match?(%r{\A(/o/[^/]+)?/files/})
    page || home_path_for(user)
  end

  def home_path_for(user)
    organization = user.last_organization if user.last_organization && user.member_of?(user.last_organization)
    organization ||= user.active_memberships.first&.organization
    organization ? organization_root_path(organization) : "/organizations/new"
  end

  def after_sign_out_path_for(_scope) = "/users/sign_in"

  def flash_now_turbo(message, kind: :notice)
    flash.now[kind] = message
    turbo_stream.replace("flash", partial: "shared/flash")
  end
end
