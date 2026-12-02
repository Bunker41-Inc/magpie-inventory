# Configurable placeholder brand (config/brand.yml). Nothing user-facing should
# hardcode a product name; use Brand.name and friends instead.
module Brand
  module_function

  def config = Rails.application.config_for(:brand)
  def name = config[:name]
  def short_name = config[:short_name]
  def tagline = config[:tagline]
  def support_email = config[:support_email]
  def mailer_from = config[:mailer_from]
  def theme_color = config[:theme_color]
  def background_color = config[:background_color]
  def legal_entity = config[:legal_entity]
  def maker = config[:maker].presence
  def maker_url = config[:maker_url].presence
  def source_url = config[:source_url]

  # The source of the version this copy runs (Changelog), which the AGPL asks a copy to offer the people using it.
  def running_source_url = source_url_for(Changelog.version) || source_url

  # A release's tag in the official repository. Nil for a copy that set SOURCE_CODE_URL to its own repository, since
  # its changes and tags are its own: it links there as given.
  def source_url_for(version) = ENV["SOURCE_CODE_URL"].present? ? nil : "#{source_url}/tree/v#{version}"
end
