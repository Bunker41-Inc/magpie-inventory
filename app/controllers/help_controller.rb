class HelpController < ApplicationController
  skip_before_action :authenticate_user!
  # Inside an organization, help keeps the app's navigation around it;
  # otherwise it's part of the public site (ADR-039).
  layout -> { tenant_request? && user_signed_in? ? "application" : (native_app? ? "auth" : "marketing") }

  def index
    @query = params[:q].to_s.strip.first(100)
    @results = HelpArticle.search(@query) if @query.present?
  end

  def show
    @article = HelpArticle.find(params[:slug])
    @document = helpers.help_document(@article)
  end
end
