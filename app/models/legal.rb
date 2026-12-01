# The deployment facts the Terms and Privacy Policy quote (config/legal.yml, ADR-037).
module Legal
  module_function

  def config = Rails.application.config_for(:legal)
  def updated_on = Date.iso8601(config[:updated_on].to_s)
  def jurisdiction = config[:jurisdiction].presence || "Ontario"
  def data_location = config[:data_location].presence
  def backup_retention_days = Integer(config[:backup_retention_days])
  def provider(kind) = config.dig(:providers, kind.to_sym).presence

  # The Terms and Privacy Policy are the hosted service's: its beta, its fees, its staff. A copy without the public
  # site (PublicSite) shows them only with LEGAL_PAGES=1, once it has its own reviewed.
  def pages? = PublicSite.enabled? || ENV["LEGAL_PAGES"] == "1"
end
