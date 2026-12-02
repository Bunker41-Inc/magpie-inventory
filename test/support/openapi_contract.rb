require "json_schemer"

# Every request to /api/v1 in an integration test is checked against docs/openapi.yaml, the API's published
# description: the endpoint and the status it answered with must be described there, and the response body must
# match the described schema. So the description can't drift from what the API returns. test/integration/
# openapi_test.rb checks the other direction: every API route is described.
module OpenapiContract
  DOCUMENT = YAML.load_file(Rails.root.join("docs/openapi.yaml")).freeze
  SCHEMER = JSONSchemer.openapi(DOCUMENT)
  VERBS = %w[get post put patch delete].freeze
  # [verb, path template, pattern for a request path]
  OPERATIONS = DOCUMENT["paths"].flat_map do |template, item|
    pattern = Regexp.new("\\A/api/v1#{template.gsub(/\{[a-z_]+\}/, "[^/]+")}\\z")
    (item.keys & VERBS).map { |verb| [ verb, template, pattern ] }
  end.freeze

  %w[get post patch put delete].each do |verb|
    define_method(verb) do |path, **options|
      super(path, **options).tap { assert_matches_openapi if path.to_s.start_with?("/api/v1") }
    end
  end

  private

  def assert_matches_openapi
    verb = request.request_method.downcase
    operation = OPERATIONS.find { |v, _, pattern| v == verb && pattern.match?(request.path) }
    # Rails routes PUT to the same update as PATCH; the description has the PATCH.
    operation ||= OPERATIONS.find { |v, _, pattern| v == "patch" && pattern.match?(request.path) } if verb == "put"
    flunk "#{verb.upcase} #{request.path} isn't described in docs/openapi.yaml" unless operation
    described_verb, template, = operation

    status = response.status.to_s
    described = DOCUMENT.dig("paths", template, described_verb, "responses", status) or
      flunk "#{verb.upcase} #{request.path} answered #{status}, which docs/openapi.yaml doesn't describe for #{described_verb.upcase} #{template}"
    pointer = "#/paths/#{pointer_token(template)}/#{described_verb}/responses/#{status}"
    if (ref = described["$ref"])
      pointer = ref
      described = DOCUMENT.dig(*ref.delete_prefix("#/").split("/"))
    end

    if described.dig("content", "application/json", "schema")
      assert_equal "application/json", response.media_type, "#{verb.upcase} #{request.path} (#{status}) isn't JSON"
      errors = SCHEMER.ref("#{pointer}/content/application~1json/schema").validate(JSON.parse(response.body))
                      .first(5).map { |e| "#{e['data_pointer'].presence || '(body)'}: #{e['error']}" }
      assert errors.empty?, "#{verb.upcase} #{request.path} (#{status}) doesn't match docs/openapi.yaml:\n  #{errors.join("\n  ")}"
    else
      assert response.body.blank?, "#{verb.upcase} #{request.path} (#{status}) has a body docs/openapi.yaml doesn't describe"
    end
  end

  # A path as one JSON Pointer token, percent-encoded for the URI fragment ("/items/{id}" -> "~1items~1%7Bid%7D").
  def pointer_token(template) = template.gsub("~", "~0").gsub("/", "~1").gsub("{", "%7B").gsub("}", "%7D")
end

ActionDispatch::IntegrationTest.include(OpenapiContract)
