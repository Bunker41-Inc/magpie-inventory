require "test_helper"

class TwoFactorTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
  end

  def enable_2fa!
    sign_in @user
    get new_two_factor_settings_path
    secret = session[:pending_otp_secret]
    post two_factor_settings_path, params: { code: ROTP::TOTP.new(secret).now }
    assert @user.reload.otp_enabled?
    sign_out @user
    secret
  end

  test "enabling requires a valid code and shows backup codes once" do
    sign_in @user
    get new_two_factor_settings_path
    post two_factor_settings_path, params: { code: "000000" }
    assert_response :unprocessable_content
    assert_not @user.reload.otp_enabled?
    post two_factor_settings_path, params: { code: ROTP::TOTP.new(session[:pending_otp_secret]).now }
    assert @user.reload.otp_enabled?
    assert_equal 10, @user.otp_backup_code_digests.size
    assert_select "ul li", 10
  end

  test "sign-in requires the second step, and codes can't be replayed" do
    secret = enable_2fa!
    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    assert_redirected_to users_two_factor_path
    get "/o/#{@org.slug}/"
    assert_redirected_to "/users/sign_in", "not signed in yet"

    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    code = ROTP::TOTP.new(secret).now
    post users_two_factor_path, params: { code: }
    assert_response :redirect
    get "/o/#{@org.slug}/"
    assert_response :success

    sign_out @user
    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    post users_two_factor_path, params: { code: }
    assert_response :unprocessable_content, "the same code can't be used twice"
  end

  test "wrong passwords still go through Devise lockout counting" do
    enable_2fa!
    post user_session_path, params: { user: { email: @user.email, password: "wrong password!!" } }
    assert_equal 1, @user.reload.failed_attempts
  end

  test "backup codes work once; too many wrong codes restart sign-in" do
    enable_2fa!
    @user.reload
    codes = TwoFactor.generate_backup_codes!(@user)
    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    post users_two_factor_path, params: { code: codes.first }
    assert_response :redirect
    assert_equal 9, @user.reload.otp_backup_code_digests.size

    sign_out @user
    post user_session_path, params: { user: { email: @user.email, password: "correct horse battery" } }
    5.times { post users_two_factor_path, params: { code: "123456" } }
    assert_redirected_to new_user_session_path
  end
end
