require "test_helper"

# The magpie's voice (design direction D, ADR-056; design/brand/MAGPIE_VOICE.md): the offline banner, the offline
# page and the key empty states.
class MagpieVoiceTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  test "the offline banner carries both lines and the mark that screens drawn offline borrow" do
    get stock_counts_path(org)
    assert_select "#offline-banner[hidden][role=status]" do |banner|
      assert_match(/\ANo signal\. I'm keeping what you record on this device/, banner.first["data-connection-offline-text-value"])
      assert_match(/\AWeak signal\. This is the copy on this device\./, banner.first["data-connection-weak-text-value"])
      assert_select "[data-magpie-mark] svg[aria-hidden=true]"
    end
  end

  test "the offline page has the magpie explain, with nothing personal in it" do
    get "/offline"
    assert_response :success
    assert_select "h1", "You're offline"
    assert_select ".label-tape", text: /No signal/
    assert_select "p", text: /This page needs a connection\. The counts you opened lately and your items still work/
    assert_no_match @user.email, response.body
  end

  test "key empty states show the magpie in place of an icon" do
    get stock_counts_path(org)
    assert_select ".card", text: /No counts yet/ do
      assert_select "div[aria-hidden=true] svg"
    end
    get items_path(org)
    assert_select ".card", text: /Add your first item/ do
      assert_select "div[aria-hidden=true] svg"
    end
  end
end
