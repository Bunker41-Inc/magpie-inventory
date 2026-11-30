# Content Security Policy. Scripts must come from this origin or carry the
# per-session nonce (importmap). No inline event handlers, no eval, no plugins,
# and the app can't be framed.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.form_action :self
    policy.frame_ancestors :none
    policy.object_src  :none
    policy.script_src  :self
    # style attributes (progress bars) and Turbo's progress-bar <style> element
    policy.style_src   :self, :unsafe_inline
    policy.img_src     :self, :data, :blob
    policy.media_src   :self, :blob
    policy.font_src    :self, :data
    policy.connect_src :self, :ws, :wss
    policy.worker_src  :self
    policy.manifest_src :self
    policy.upgrade_insecure_requests true if Rails.env.production?
  end

  # Nonce only on scripts: adding one to style-src would disable 'unsafe-inline' for styles.
  config.content_security_policy_nonce_generator = ->(request) { request.session.id.to_s.presence || SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]
  config.content_security_policy_nonce_auto = true
end
