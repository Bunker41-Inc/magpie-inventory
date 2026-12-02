class ApiDocsController < ApplicationController
  skip_before_action :authenticate_user!
  layout "auth"
  def show; end

  # docs/openapi.yaml, the API's OpenAPI 3.1 description, with this copy's name and address filled in, as YAML or
  # JSON. Public, and readable from other sites so API tools and viewers can load it.
  def openapi
    document = self.class.openapi_document.deep_dup
    document["info"]["title"] = "#{Brand.name} API"
    document["servers"] = [ { "url" => "#{request.base_url}/api/v1", "description" => Brand.name } ]
    response.headers["Access-Control-Allow-Origin"] = "*"
    if params[:format] == "json"
      render json: document
    else
      render plain: document.to_yaml, content_type: "application/yaml"
    end
  end

  def self.openapi_document = @openapi_document ||= YAML.load_file(Rails.root.join("docs/openapi.yaml")).freeze
end
