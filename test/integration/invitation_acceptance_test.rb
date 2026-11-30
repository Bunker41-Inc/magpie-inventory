require "test_helper"

class InvitationAcceptanceTest < ActionDispatch::IntegrationTest
  setup do
    @org, @inviter, = setup_org
    @role = @org.roles.find_by!(key: "member")
  end

  def invite(email) = @org.invitations.create!(email:, role: @role, invited_by: @inviter)

  test "someone new creates an account from the invitation" do
    invitation = invite("new-person@example.com")
    get invitation_acceptance_path(invitation.token)
    assert_response :success
    assert_select "input[name='user[password]']"

    post invitation_acceptance_path(invitation.token), params: { user: { name: "Nia", password: "a long enough password", password_confirmation: "a long enough password" } }
    assert_match %r{/o/#{@org.slug}/?\z}, response.location
    user = User.find_by!(email: "new-person@example.com")
    assert @org.memberships.exists?(user:, role: @role)
  end

  test "someone signed in with the invited email joins with one click" do
    existing = create_user(email: "existing@example.com")
    invitation = invite("existing@example.com")
    sign_in existing
    get invitation_acceptance_path(invitation.token)
    assert_response :success
    assert_select "p", text: /Signed in as existing@example.com/
    assert_select "[role=alert]", count: 0
    assert_select "input[name='user[password]']", count: 0

    post invitation_acceptance_path(invitation.token)
    assert_match %r{/o/#{@org.slug}/?\z}, response.location
    assert @org.memberships.exists?(user: existing)
  end

  test "someone signed in with a different email is told before and after accepting" do
    other = create_user(email: "someone-else@example.com")
    invitation = invite("invited@example.com")
    sign_in other
    get invitation_acceptance_path(invitation.token)
    assert_response :success
    assert_select "[role=alert]", text: /sent to invited@example.com/

    post invitation_acceptance_path(invitation.token)
    assert_redirected_to invitation_acceptance_path(invitation.token)
    assert_not @org.memberships.exists?(user: other)
  end

  test "unknown tokens show the invalid page" do
    get invitation_acceptance_path("not-a-token")
    assert_response :not_found
  end
end
