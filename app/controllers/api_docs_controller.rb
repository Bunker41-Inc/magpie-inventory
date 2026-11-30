class ApiDocsController < ApplicationController
  skip_before_action :authenticate_user!
  layout "auth"
  def show; end
end
