# Plan definitions from config/plans.yml.
Plan = Data.define(:key, :name, :stripe_price_id, :limits, :features, :api) do
  def self.config = Rails.application.config_for(:plans)
  def self.all = config[:plans].map { |key, attrs| from(key, attrs) }
  def self.find(key) = all.find { |p| p.key == key.to_s } || find_default
  def self.find_default = all.find { |p| p.key == config[:default_plan].to_s } || all.first

  def self.from(key, attrs)
    new(key: key.to_s, name: attrs[:name], stripe_price_id: attrs[:stripe_price_id].presence,
        limits: (attrs[:limits] || {}).to_h.transform_keys(&:to_s), features: attrs[:features], api: attrs.fetch(:api, true))
  end

  def limit(resource) = limits[resource.to_s]
  def feature_allowed?(feature) = features == "all" || Array(features).map(&:to_s).include?(feature.to_s)
  def purchasable? = stripe_price_id.present?
end
