class StockCountLinesController < ApplicationController
  before_action :set_count
  rescue_from Counts::Error do |e|
    redirect_back fallback_location: review_stock_count_path(@count), alert: e.message, status: :see_other
  end

  def recount
    lines = @count.lines.where(id: Array(params[:line_ids]))
    Counts::Workflow.request_recount!(count: @count, actor: current_membership, lines: lines.to_a, note: params[:note])
    redirect_to stock_count_path(@count, filter: "todo"), notice: "#{helpers.pluralize(lines.size, 'line')} sent back for recount.", status: :see_other
  end

  # Decide many at once: the lines ticked on the review screen, or every line still waiting.
  def resolve_all
    resolution = params[:resolution].to_s
    lines = if params[:line_ids].present?
      @count.lines.where(id: Array(params[:line_ids])).to_a
    else
      Counts::Analysis.for(@count).unresolved.map(&:line)
    end
    StockCount.transaction { lines.each { |line| Counts::Workflow.resolve!(count: @count, actor: current_membership, line:, resolution:) } }
    choice = resolution == "adjust" ? "Using your count" : "Keeping the expected number"
    redirect_to review_stock_count_path(@count), notice: "#{choice} for #{helpers.pluralize(lines.size, 'line')}.", status: :see_other
  end

  def resolve
    line = @count.lines.find(params[:id])
    Counts::Workflow.resolve!(count: @count, actor: current_membership, line:, resolution: params[:resolution], note: params[:note])
    # Redirect back: Turbo morphs the page (scroll kept), so the summary and the
    # Complete button update together.
    redirect_to review_stock_count_path(@count, filter: params[:filter]), status: :see_other
  end

  private

  def set_count = @count = current_organization.stock_counts.find(params[:stock_count_id])
end
