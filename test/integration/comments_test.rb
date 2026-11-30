require "test_helper"

class CommentsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, = setup_org
    @sam = create_user(name: "Sam Ortiz")
    add_member(@org, @sam, "member")
    @item = create_item(@org, name: "Generator")
    sign_in @user
  end

  test "commenting with a mention notifies the person" do
    post comments_path(script_name: "/o/#{@org.slug}"), params: { comment: { commentable_type: "Item", commentable_id: @item.id, body: "Can you check the oil, @sam?" } }
    comment = @org.comments.sole
    assert_equal [ @sam.id ], comment.mentioned_user_ids
    assert Notification.exists?(user: @sam, kind: "mention")
    get "/o/#{@org.slug}/items/#{@item.id}"
    assert_select "#comments", /check the oil/
  end

  test "comments can't target another organization's records or contain HTML" do
    other_org, = setup_org
    foreign = create_item(other_org)
    post comments_path(script_name: "/o/#{@org.slug}"), params: { comment: { commentable_type: "Item", commentable_id: foreign.id, body: "hi" } }
    assert_response :not_found
    post comments_path(script_name: "/o/#{@org.slug}"), params: { comment: { commentable_type: "User", commentable_id: @user.id, body: "hi" } }
    assert_response :not_found
    post comments_path(script_name: "/o/#{@org.slug}"), params: { comment: { commentable_type: "Item", commentable_id: @item.id, body: "<script>alert(1)</script>" } }
    get "/o/#{@org.slug}/items/#{@item.id}"
    assert_no_match "<script>alert(1)</script>", response.body
  end
end
