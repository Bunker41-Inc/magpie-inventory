class HelpController < ApplicationController
  skip_before_action :authenticate_user!
  # Inside an organization, help keeps the app's navigation around it;
  # otherwise it's part of the public site (ADR-039), where there is one (PublicSite).
  layout -> { tenant_request? && user_signed_in? ? "application" : (native_app? || !PublicSite.enabled? ? "auth" : "marketing") }

  helper_method :help_guides, :help_lead_chapter

  def index
    @query = params[:q].to_s.strip.first(100)
    @results = HelpArticle.search(@query, help_guides) if @query.present?
  end

  def show
    @article = HelpArticle.find(params[:slug])
    respond_to do |format|
      format.html { @document = helpers.help_document(@article) }
      # The guide as Markdown, for AI assistants and other tools (ADR-084).
      format.md do
        expires_in 1.hour, public: true
        render plain: helpers.help_markdown(@article), content_type: "text/markdown"
      end
    end
  end

  private

  def reader? = tenant_request? && user_signed_in? && current_organization.present?

  # Inside an organization, the guides for the modules it uses, and crew get theirs first without the managers'
  # (ADR-062). Any guide still opens from a link; the public site lists them all.
  def help_guides
    @help_guides ||= reader? ? HelpArticle.for_reader(features: current_organization.features, crew: crew_screens?) : HelpArticle.all
  end

  def help_lead_chapter = ("frontline" if reader? && crew_screens?)
end
