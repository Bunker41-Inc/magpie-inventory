require "test_helper"

# Accepting the Terms: the notice sits just above the button that accepts them, on signing up and on accepting an
# invitation, and each person's account records which version they accepted and when (User#accept_current_terms).
class TermsAcceptanceTest < ActionDispatch::IntegrationTest
  PASSWORD = "a long enough password"

  teardown { ENV.delete("PUBLIC_SITE"); ENV.delete("LEGAL_PAGES") }

  def assert_notice_above(button, text)
    form = css_select("form").find { |f| f.at_css("input[type=submit][value='#{button}']") }
    assert form, "no form with #{button}"
    notice = form.css("p").find { |p| p.text.include?(text) }
    assert notice, "no notice saying #{text}"
    assert_equal [ "/legal/terms", "/legal/privacy" ], notice.css("a").map { |a| a["href"] }
    submit = form.at_css("input[type=submit][value='#{button}']")
    assert form.to_html.index(notice.to_html) < form.to_html.index(submit.to_html), "the notice comes before #{button}"
  end

  test "signing up shows the notice above Create account and records the version accepted" do
    get new_user_registration_path
    assert_notice_above "Create account", "By creating an account, you agree to the Terms of Service"

    travel_to Time.zone.parse("2026-12-05 10:00") do
      post user_registration_path, params: { user: { name: "Sam", email: "sam@example.com", password: PASSWORD, password_confirmation: PASSWORD } }
    end
    user = User.find_by!(email: "sam@example.com")
    assert_equal Legal.updated_on.iso8601, user.terms_version
    assert_equal Time.zone.parse("2026-12-05 10:00"), user.terms_accepted_at
  end

  test "accepting an invitation shows the notice above Accept invitation and records it, new account or not" do
    org, inviter, = setup_org
    role = org.roles.find_by!(key: "member")

    invitation = org.invitations.create!(email: "nia@example.com", role:, invited_by: inviter)
    get invitation_acceptance_path(invitation.token)
    assert_notice_above "Accept invitation", "By accepting, you confirm you're at least 16, agree to the Terms of Service"
    post invitation_acceptance_path(invitation.token), params: { user: { name: "Nia", password: PASSWORD, password_confirmation: PASSWORD } }
    assert_equal Legal.updated_on.iso8601, User.find_by!(email: "nia@example.com").terms_version

    existing = create_user(email: "lee@example.com")
    assert_nil existing.terms_version
    sign_in existing
    invitation = org.invitations.create!(email: "lee@example.com", role:, invited_by: inviter)
    get invitation_acceptance_path(invitation.token)
    assert_notice_above "Accept invitation", "By accepting, you confirm you're at least 16"
    post invitation_acceptance_path(invitation.token)
    assert_equal Legal.updated_on.iso8601, existing.reload.terms_version
    assert existing.terms_accepted_at
  end

  test "a copy without the Terms and Privacy pages has nothing to accept" do
    ENV["PUBLIC_SITE"] = "0"
    get new_user_registration_path
    assert_no_match "you agree to the", response.body
    post user_registration_path, params: { user: { name: "First", email: "first@example.com", password: PASSWORD, password_confirmation: PASSWORD } }
    user = User.find_by!(email: "first@example.com")
    assert_nil user.terms_version
    assert_nil user.terms_accepted_at
  end
end
