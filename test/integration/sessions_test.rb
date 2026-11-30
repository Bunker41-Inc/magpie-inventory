require "test_helper"

class SessionsTest < ActionDispatch::IntegrationTest
  test "every sign-in is recorded and revoking it signs the device out" do
    org, user, = setup_org
    post user_session_path, params: { user: { email: user.email, password: "correct horse battery" } }
    session_record = user.user_sessions.active.sole
    get "/o/#{org.slug}/"
    assert_response :success

    session_record.revoke!
    get "/o/#{org.slug}/"
    assert_redirected_to "/users/sign_in"
  end

  test "signing out revokes the session record" do
    _, user, = setup_org
    post user_session_path, params: { user: { email: user.email, password: "correct horse battery" } }
    delete destroy_user_session_path
    assert_equal 0, user.user_sessions.active.count
  end

  test "changing password signs out other devices" do
    _, user, = setup_org
    other = UserSession.start!(user)
    sign_in user
    get account_path
    patch password_account_path, params: { user: { current_password: "correct horse battery", password: "an even better passphrase", password_confirmation: "an even better passphrase" } }
    assert_redirected_to security_account_path
    assert other.reload.revoked?
  end
end

class SignInPageTest < ActionDispatch::IntegrationTest
  test "the sign-in form posts to Devise's session endpoint" do
    get new_user_session_path
    assert_select "form[action=?][method=post]", user_session_path
  end

  test "revoking a device from the security page" do
    _, user, = setup_org
    other = UserSession.start!(user)
    sign_in user
    delete device_path(other)
    assert other.reload.revoked?
  end
end
