require "test_helper"

class TenantStreamsChannelTest < ActionCable::Channel::TestCase
  tests TenantStreamsChannel

  setup do
    @org, @member, @owner = setup_org
    loc = create_location(@org)
    item = create_item(@org)
    stock!(item, loc, 1, actor: @owner)
    @count = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "everything").tap(&:save).count
    @signed = Turbo::StreamsChannel.signed_stream_name([ @count, :counting ])
  end

  test "members subscribe" do
    stub_connection current_user: @member
    subscribe signed_stream_name: @signed
    assert subscription.confirmed?
  end

  test "a validly signed stream name is not enough for a non-member" do
    stub_connection current_user: create_user
    subscribe signed_stream_name: @signed
    assert subscription.rejected?
  end

  test "removed members lose their subscription rights" do
    user = create_user
    add_member(@org, user, "member").update!(status: "suspended")
    stub_connection current_user: user
    subscribe signed_stream_name: @signed
    assert subscription.rejected?
  end

  test "forged stream names are rejected" do
    stub_connection current_user: @member
    subscribe signed_stream_name: "forged--signature"
    assert subscription.rejected?
  end
end
