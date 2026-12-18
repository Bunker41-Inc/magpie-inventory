require "test_helper"

# What the getting-started emails say and link to, and turning them off (ADR-098).
class CheckInEmailsTest < ActionDispatch::IntegrationTest
  setup do
    @env = ENV.to_h.slice("CHECK_IN_EMAILS", "CHECK_IN_SIGNATURE", "BRAND_MAILING_ADDRESS")
    ENV["CHECK_IN_EMAILS"] = "1"
    @org, @owner, = setup_org(name: "Corner Café")
    @owner.update!(name: "Sam Rivera")
  end

  teardown do
    %w[CHECK_IN_EMAILS CHECK_IN_SIGNATURE BRAND_MAILING_ADDRESS].each { |key| ENV.delete(key) }
    ENV.update(@env)
  end

  def mail(kind, **params) = CheckInMailer.with(user: @owner, organization: @org, **params).public_send(kind)
  def html(message) = Nokogiri::HTML(message.html_part.body.to_s)
  def links(message) = html(message).css("a").to_h { |a| [ a.text.strip, a["href"] ] }

  # Every link in an email opens for the person it's for.
  def assert_links_open(message, *labels)
    sign_in @owner
    labels.each do |label|
      href = links(message).fetch(label)
      get URI(href).path
      assert_response :success, "#{label}: #{href}"
    end
  end

  test "each says why it came, signs off, takes replies, and can be turned off in one click" do
    message = mail(:items)
    assert_equal [ @owner.email ], message.to
    assert_equal "Sam Rivera <#{@owner.email}>", message[:to].value
    assert_equal [ Brand.support_email ], message.reply_to
    assert_equal [ "no-reply@magpieinventory.com" ], message.from
    off = message["List-Unsubscribe"].value[/\A<(.+)>\z/, 1]
    assert_equal "List-Unsubscribe=One-Click", message["List-Unsubscribe-Post"].value
    assert_equal off, links(message)["Turn off these emails"]
    text = message.text_part.body.to_s
    assert_includes text, "Hi Sam,"
    assert_includes text, "You're getting this because Corner Café is new on Magpie and you're one of its owners."
    assert_includes text, "Turn off these emails: #{off}"
    assert_includes text, "The Magpie team"
    assert_includes text, Brand.legal_entity

    ENV["CHECK_IN_SIGNATURE"] = "Jay"
    ENV["BRAND_MAILING_ADDRESS"] = "1 Example St, Sault Ste. Marie, ON"
    text = mail(:items).text_part.body.to_s
    assert_match(/\nJay\n/, text)
    assert_includes text, "#{Brand.legal_entity}, 1 Example St, Sault Ste. Marie, ON"
  end

  test "getting your items in" do
    message = mail(:items)
    assert_equal "Getting your items into Magpie", message.subject
    assert_includes message.text_part.body.to_s, "an export from Sortly, Trakr or Shopify"
    assert_links_open message, "Import a file", "add an item"
  end

  test "your first count" do
    create_item(@org)
    create_item(@org)
    message = mail(:first_count)
    assert_equal "Ready for your first count?", message.subject
    assert_includes message.text_part.body.to_s, "You have 2 items in Corner Café."
    assert_links_open message, "Start a count"
  end

  test "an import that stopped, or was left" do
    import = @org.imports.create!(user: @owner, filename: "stock.xlsx", status: "failed", failure: "PG::Error deep inside")
    message = mail(:import, import:)
    assert_equal "Your import of stock.xlsx stopped", message.subject
    text = message.text_part.body.to_s
    assert_includes text, "Rows it had already brought in are kept, and you can safely run the file again."
    assert_not_includes text, "PG::Error", "not the technical reason"
    assert_includes text, "You're getting this because you started this import."
    assert_links_open message, "Open the import"

    import.update!(status: "validated")
    message = mail(:import, import:)
    assert_equal "Your import of stock.xlsx isn't finished", message.subject
    assert_includes message.text_part.body.to_s, "nothing has been brought in yet"
    assert_links_open message, "Finish the import"
  end

  test "did it fit, the last one" do
    message = mail(:quiet)
    assert_equal "Did Magpie fit what you needed?", message.subject
    assert_includes message.text_part.body.to_s, "We won't send another email like this one."
  end

  test "invitations that ran out" do
    role = @org.roles.find_by!(key: "member")
    invitation = @org.invitations.create!(email: "lee@example.com", role:, invited_by: @owner)
    message = mail(:invitations_expired, invitations: [ invitation ])
    assert_equal "lee@example.com didn't join Corner Café", message.subject
    assert_includes message.text_part.body.to_s, "Invitations last 7 days."
    assert_links_open message, "Invite again"
  end

  test "the invitation reminder opens the invitation, and has nothing to turn off" do
    invitation = @org.invitations.create!(email: "lee@example.com", role: @org.roles.find_by!(key: "member"), invited_by: @owner)
    token = invitation.remind!
    message = CheckInMailer.with(invitation:, token:, organization: @org).invitation_reminder
    assert_equal [ "lee@example.com" ], message.to
    assert_nil message["List-Unsubscribe"]
    assert_includes message.text_part.body.to_s, "Sam Rivera invited you to join Corner Café on Magpie as Member"
    get URI(links(message).fetch("Accept the invitation")).path
    assert_response :success
    assert_select "h1", "Join Corner Café"
  end

  test "turning them off from the link, and back on" do
    path = URI(links(mail(:items)).fetch("Turn off these emails")).path
    get path
    assert_response :success
    assert_select "h1", "Getting-started emails"
    assert_includes response.body, @owner.email
    post path
    assert_redirected_to path
    assert_not CheckIns.wanted_by?(@owner.reload)
    follow_redirect!
    assert_select "[role=status], [role=alert], .flash, body", /you won't get these emails any more/
    assert_select "button", "Turn them back on"
    post path, params: { on: "1" }
    assert CheckIns.wanted_by?(@owner.reload)

    get "/emails/getting-started/#{CheckIns.off_token(@owner).reverse}"
    assert_response :not_found
    assert_select "h1", "This link isn't valid"
  end

  test "a mail app's one-click unsubscribe needs no form token" do
    path = URI(links(mail(:items)).fetch("Turn off these emails")).path
    forgery = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    post path, params: "List-Unsubscribe=One-Click", headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }
    assert_response :see_other
    assert_not CheckIns.wanted_by?(@owner.reload)
  ensure
    ActionController::Base.allow_forgery_protection = forgery
  end

  test "notification settings turn them off for the account" do
    sign_in @owner
    get notification_settings_path(script_name: "/o/#{@org.slug}")
    assert_select "input[type=checkbox][name=check_ins][checked]"
    assert_select "label", /Getting-started emails/
    patch notification_settings_path(script_name: "/o/#{@org.slug}"), params: { check_ins_shown: "1", email_frequency: "immediate" }
    assert_not CheckIns.wanted_by?(@owner.reload)
    patch notification_settings_path(script_name: "/o/#{@org.slug}"), params: { check_ins_shown: "1", check_ins: "1", email_frequency: "immediate" }
    assert CheckIns.wanted_by?(@owner.reload)

    ENV.delete("CHECK_IN_EMAILS")
    get notification_settings_path(script_name: "/o/#{@org.slug}")
    assert_select "input[name=check_ins]", count: 0
    patch notification_settings_path(script_name: "/o/#{@org.slug}"), params: { check_ins_shown: "1", email_frequency: "immediate" }
    assert CheckIns.wanted_by?(@owner.reload), "nothing to change where they're not sent"
  end

  test "the Privacy Policy says so where they're sent" do
    get legal_path("privacy")
    assert_includes response.body, "a few emails while an organization you own is new, to help it get going"
    assert_includes response.body, "Getting-started emails can be turned off there too, or from the link in each one."
    ENV.delete("CHECK_IN_EMAILS")
    get legal_path("privacy")
    assert_not_includes response.body, "Getting-started emails"
  end
end
