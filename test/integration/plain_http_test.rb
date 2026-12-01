require "test_helper"
require "open3"

# A copy tried over plain HTTP (install.sh's third choice: FORCE_SSL=false, docs/SELF_HOSTING.md) mustn't point
# browsers at HTTPS it doesn't have. With upgrade-insecure-requests in the Content-Security-Policy, the browser sent
# the redirect after every form to https://, so signing up created the account but the page never moved on. These boot
# the app as a production copy does, since that's the only place the setting differs.
class PlainHttpTest < ActiveSupport::TestCase
  def production_settings(force_ssl:)
    script = 'puts [ Rails.application.config.content_security_policy.directives.key?("upgrade-insecure-requests"), ' \
             "Devise.rememberable_options[:secure] ].to_json"
    env = { "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1", "ACTIVE_STORAGE_SERVICE" => "local", "FORCE_SSL" => force_ssl.to_s }
    output, status = Open3.capture2e(env, "bin/rails", "runner", script, chdir: Rails.root.to_s)
    assert status.success?, output
    upgrade, secure_remember_me = JSON.parse(output.lines.last)
    { upgrade:, secure_remember_me: }
  end

  test "over plain HTTP, browsers aren't sent to HTTPS and the remember-me cookie isn't HTTPS-only" do
    assert_equal({ upgrade: false, secure_remember_me: false }, production_settings(force_ssl: false))
  end

  test "where HTTPS is required, as it is by default, both are" do
    assert_equal({ upgrade: true, secure_remember_me: true }, production_settings(force_ssl: true))
  end
end
