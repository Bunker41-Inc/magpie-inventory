require "test_helper"

# docs/openapi.yaml, the API's OpenAPI 3.1 description. Every API response in the integration tests is also checked
# against it (test/support/openapi_contract.rb).
class OpenapiTest < ActionDispatch::IntegrationTest
  test "it's a valid OpenAPI 3.1 document" do
    errors = OpenapiContract::SCHEMER.validate.first(5).map { |e| "#{e['data_pointer']}: #{e['error']}" }
    assert_empty errors
  end

  test "it describes every API route, and nothing the API doesn't have" do
    routes = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      [ route.verb.downcase, path.delete_prefix("/api/v1").gsub(/:([a-z_]+)/, '{\1}') ] if path.start_with?("/api/v1/")
    end
    # Rails routes PUT to the same update as PATCH; the description has the PATCH.
    routes.reject! { |verb, path| verb == "put" && routes.include?([ "patch", path ]) }
    described = OpenapiContract::OPERATIONS.map { |verb, path, _| [ verb, path ] }
    assert_equal described.sort, routes.sort
  end

  test "each copy serves it with its own name and address, as YAML or JSON" do
    get "/docs/api/openapi.yaml"
    assert_response :success
    assert_equal "application/yaml", response.media_type
    assert_equal "*", response.headers["Access-Control-Allow-Origin"]
    yaml = YAML.safe_load(response.body)
    assert_equal "http://www.example.com/api/v1", yaml.dig("servers", 0, "url")
    assert_equal "#{Brand.name} API", yaml.dig("info", "title")
    assert_equal OpenapiContract::DOCUMENT["paths"], yaml["paths"]

    get "/docs/api/openapi.json"
    assert_response :success
    assert_equal yaml, response.parsed_body

    get "/docs/api/openapi.xml"
    assert_response :not_found
  end

  test "the API reference links to it" do
    get "/docs/api"
    assert_select "a[href=?]", "/docs/api/openapi.yaml"
    assert_select "a[href=?]", "/docs/api/openapi.json"
  end
end
