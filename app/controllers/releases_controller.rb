# What's new: each release's notes from CHANGELOG.md, and the version this copy runs (Changelog). Public, on every
# copy, laid out like Help: inside an organization it keeps the app's navigation, otherwise it's part of the public
# site where there is one.
class ReleasesController < ApplicationController
  skip_before_action :authenticate_user!
  layout -> { tenant_request? && user_signed_in? ? "application" : (native_app? || !PublicSite.enabled? ? "auth" : "marketing") }

  def index
    @version = Changelog.version
    @releases = Changelog.releases
  end
end
