require "test_helper"

class OfflineCatalogEndpointTest < ActionDispatch::IntegrationTest
  test "a member's device gets what it keeps offline, never from a cache, and only for their organization" do
    org, user, owner = setup_org
    stock!(create_item(org, name: "Milk"), create_location(org, name: "Freezer"), 3, actor: owner)
    other = create_organization
    sign_in user

    get "/o/#{org.slug}/offline/catalog"
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal [ "Milk" ], response.parsed_body["items"].map { |i| i["name"] }
    assert_equal [ "3" ], response.parsed_body["levels"].map { |l| l["quantity"] }

    get "/o/#{other.slug}/offline/catalog"
    assert_response :not_found
  end
end
