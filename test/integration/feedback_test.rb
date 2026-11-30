require "test_helper"

# "Send feedback" (ADR-037): emailed to the support address with the page,
# device and organization, answered by replying, and back where you were.
class FeedbackTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @org, @user, = setup_org(name: "Corner Café")
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "the menus link to it, starting from the page you're on" do
    get items_path(org)
    assert_select "aside a[href=?]", new_feedback_path(org.merge(from: "/o/#{@org.slug}/items")), text: /Send feedback/
    assert_select "a[href=?]", new_feedback_path(org.merge(from: "/o/#{@org.slug}/items")), text: /Send feedback/, minimum: 2
  end

  test "feedback is emailed to support with the page, device and organization, and replies go to the sender" do
    get new_feedback_path(org.merge(from: "/o/#{@org.slug}/items"))
    assert_response :success
    assert_select "textarea[name='feedback[message]'][required][maxlength='#{Feedback::MAX_LENGTH}']"
    assert_select "input[type=hidden][name='feedback[page]'][value=?]", "/o/#{@org.slug}/items"

    assert_enqueued_emails 1 do
      post feedback_path(org), params: { feedback: { message: "  The count screen is great. Could it show bin numbers?  ", page: "/o/#{@org.slug}/items" } },
                               headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)" }
    end
    assert_redirected_to "/o/#{@org.slug}/items"
    assert_equal "Thanks, your feedback was sent.", flash[:notice]

    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ Brand.support_email ], mail.to
    assert_equal [ @user.email ], mail.reply_to
    assert_equal "Feedback from #{@user.name} at Corner Café", mail.subject
    body = mail.text_part.body.to_s
    assert_includes body, "The count screen is great. Could it show bin numbers?"
    assert_includes body, "Corner Café (#{@org.slug})"
    assert_includes body, "/o/#{@org.slug}/items"
    assert_includes body, "iPhone OS 18_0"
    assert_includes body, "Using: Browser"
  end

  test "an empty or overlong message isn't sent" do
    assert_no_enqueued_emails do
      post feedback_path(org), params: { feedback: { message: "   ", page: "" } }
      assert_response :unprocessable_content
      assert_select "[role=alert]", /is empty/
      post feedback_path(org), params: { feedback: { message: "a" * (Feedback::MAX_LENGTH + 1), page: "" } }
      assert_response :unprocessable_content
      assert_select "[role=alert]", /too long/
    end
  end

  test "it only ever returns to a page on this site" do
    get new_feedback_path(org.merge(from: "https://evil.example/phish"))
    assert_select "input[type=hidden][name='feedback[page]']" do |inputs|
      assert inputs.first["value"].blank?
    end
    post feedback_path(org), params: { feedback: { message: "Hello", page: "//evil.example/phish" } }
    assert_redirected_to "/o/#{@org.slug}/"
  end

  test "it works outside an organization too, and is rate limited" do
    5.times { post feedback_path, params: { feedback: { message: "Setting up", page: "" } } }
    assert_enqueued_emails 5
    post feedback_path, params: { feedback: { message: "One more", page: "" } }
    assert_redirected_to new_feedback_path
    assert_match "lot of feedback", flash[:alert]
    assert_enqueued_emails 5
  end

  test "signed out, it asks you to sign in; on the demo site it's off" do
    sign_out @user
    get new_feedback_path
    assert_redirected_to new_user_session_path
    sign_in @user
    ENV["DEMO_SITE"] = "1"
    get items_path(org)
    assert_select "a", text: /Send feedback/, count: 0
    post feedback_path(org), params: { feedback: { message: "Hi", page: "" } }
    assert_equal DemoSite::MESSAGE, flash[:alert]
    assert_no_enqueued_emails
  ensure
    ENV.delete("DEMO_SITE")
  end
end
