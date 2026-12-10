# The inventory guides (LearnArticle, ADR-085): part of the public site, so only where there is one (PublicSite).
class LearnController < ApplicationController
  skip_before_action :authenticate_user!
  layout "marketing"

  def index
    @articles = LearnArticle.all
  end

  def show
    @article = LearnArticle.find(params[:slug])
    respond_to do |format|
      format.html { @document = @article.document }
      # The guide as Markdown, for AI assistants and other tools, as the help guides are (ADR-084).
      format.md do
        expires_in 1.hour, public: true
        render plain: @article.markdown(link: ->(path) { "#{request.base_url}#{path}" }), content_type: "text/markdown"
      end
    end
  end
end
