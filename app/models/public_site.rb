# The public site (ADR-036) and open sign-up are for magpieinventory.com. Every other copy (ADR-043) starts
# without them: its address opens on sign-in, Help and the Terms keep the plainer sign-in layout, search engines
# are asked to stay away, and after the first account (the person setting it up) people join by invitation.
#
#   PUBLIC_SITE=1   the home page, /features, /compare, the business pages and the sitemap, and open sign-up
#   OPEN_SIGNUP=1   open sign-up without the public site
#
# Development and test have the public site on unless PUBLIC_SITE says otherwise; production has it off.
module PublicSite
  module_function

  def enabled? = ENV.fetch("PUBLIC_SITE") { Rails.env.production? ? "0" : "1" } == "1"

  def open_signup? = enabled? || ENV["OPEN_SIGNUP"] == "1" || !User.exists?
end
