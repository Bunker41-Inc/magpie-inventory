# Optional modules (Settings › Features). Turning a feature off hides it and
# blocks its screens; data is kept and reappears when it's turned back on.
module FeatureGate
  extend ActiveSupport::Concern

  class_methods do
    def requires_feature(key, **options)
      before_action(options) do
        unless current_organization.feature?(key)
          redirect_to dashboard_path, alert: "#{Organization::FEATURES.dig(key.to_s, :label)} is turned off. An admin can turn it on in Settings.", status: :see_other
        end
      end
    end
  end
end
