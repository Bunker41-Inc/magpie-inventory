require "test_helper"

# A copy without the public site (PublicSite, ADR-043): it opens on sign-in (sign-up until its first account),
# the sales pages and sitemap aren't there, search engines are asked to stay away, and people join by invitation.
class SelfHostedTest < ActionDispatch::IntegrationTest
  setup { ENV["PUBLIC_SITE"] = "0" }
  teardown { ENV.delete("PUBLIC_SITE"); ENV.delete("OPEN_SIGNUP"); ENV.delete("LEGAL_PAGES") }

  def sign_up(email)
    post user_registration_path, params: { user: { name: "Sam", email:, password: "a long enough password", password_confirmation: "a long enough password" } }
  end

  test "the address opens on sign-up for the first account, then on sign-in" do
    get root_path
    assert_redirected_to new_user_registration_path
    follow_redirect!
    assert_select "p", text: "The first account sets up #{Brand.name} here. Invite everyone else from inside."
    assert_no_match "No credit card", response.body
    assert_difference -> { User.count }, 1 do
      sign_up("first@example.com")
    end
    assert User.find_by!(email: "first@example.com").confirmed?, "the first account needs no email to confirm it"
    delete destroy_user_session_path
    get root_path
    assert_redirected_to new_user_session_path
  end

  test "the sales pages and the sitemap aren't there, and search engines are asked to stay away" do
    [ "/features", "/compare", "/open-source", "/for/plumbing-hvac-electrical", "/sitemap.xml" ].each do |path|
      get path
      assert_response :not_found, path
    end
    get "/robots.txt"
    assert_equal "User-agent: *\nDisallow: /\n", response.body
  end

  test "sign-in, sign-up and help keep the plain layout, without the sales pages or the pitch beside the form" do
    [ new_user_registration_path, new_user_session_path, help_path, help_article_path("getting-started") ].each do |path|
      get path
      assert_response :success, path
      assert_select "a[href='/features'], a[href='/compare'], a[href^='/for/']", 0, path
      assert_select "nav[aria-label=Main]", 0, path
      assert_select "aside[aria-label='About #{Brand.name}']", 0, path
      assert_select "a[aria-label='Open source: what it means']", 0, path
    end
  end

  test "the hosted service's Terms and Privacy Policy aren't shown or agreed to, unless the copy turns them on" do
    [ "/legal/terms", "/legal/privacy" ].each do |path|
      get path
      assert_response :not_found, path
    end
    get new_user_registration_path
    assert_select "a[href='/legal/terms'], a[href='/legal/privacy']", 0
    assert_no_match "By creating an account, you agree", response.body

    ENV["LEGAL_PAGES"] = "1"
    get "/legal/terms"
    assert_response :success
    assert_select "nav[aria-label=Main]", 0
    get new_user_registration_path
    assert_select "footer a[href='/legal/privacy']", text: "Privacy"
    assert_match "By creating an account, you agree", response.body
  end

  test "after the first account, new accounts are by invitation" do
    create_user(email: "owner@example.com")
    get new_user_session_path
    assert_select "a[href=?]", new_user_registration_path, 0
    get new_user_registration_path
    assert_redirected_to new_user_session_path
    assert_equal "New accounts here are by invitation. Ask someone in your organization to invite you.", flash[:alert]
    assert_no_difference -> { User.count } do
      sign_up("stranger@example.com")
    end
    assert_redirected_to new_user_session_path
  end

  test "an invitation still creates an account" do
    org, inviter, = setup_org
    invitation = org.invitations.create!(email: "new-person@example.com", role: org.roles.find_by!(key: "member"), invited_by: inviter)
    post invitation_acceptance_path(invitation.token), params: { user: { name: "Nia", password: "a long enough password", password_confirmation: "a long enough password" } }
    assert org.memberships.exists?(user: User.find_by!(email: "new-person@example.com"))
  end

  test "OPEN_SIGNUP=1 keeps sign-up open without the public site" do
    ENV["OPEN_SIGNUP"] = "1"
    create_user(email: "owner@example.com")
    get new_user_session_path
    assert_select "a[href=?]", new_user_registration_path
    assert_difference -> { User.count }, 1 do
      sign_up("colleague@example.com")
    end
    assert_not User.find_by!(email: "colleague@example.com").confirmed?, "only the first account skips confirming its email"
  end

  test "production has the public site only with PUBLIC_SITE=1; development and test have it unless told otherwise" do
    ENV.delete("PUBLIC_SITE")
    assert PublicSite.enabled?
    Rails.env = "production"
    assert_not PublicSite.enabled?
    ENV["PUBLIC_SITE"] = "1"
    assert PublicSite.enabled?
  ensure
    Rails.env = "test"
  end
end
