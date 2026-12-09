class StockCountsController < ApplicationController
  before_action :set_count, except: %i[index new create]
  before_action -> { authorize!("counts.manage") }, only: %i[new create start void edit update destroy]
  rescue_from Counts::Error, with: :count_error

  LINES_PER_PAGE = 100

  def index
    visible = visible_counts
    @active = visible.active.recent.includes(:assignees)
    @finished = Paginator.new(visible.finished.recent, page: params[:page], per: 25)
    @templates = current_organization.count_templates.order(:next_run_on) if can?("counts.manage")
    @overview = counting_overview(visible)
    # What's often miscounted, to count more often (ADR-079): for the people who plan and review counts.
    if can?("counts.manage") || can?("counts.approve")
      often_off = Counts::OftenOff.new(current_organization)
      @often_off = { items: often_off.items, places: often_off.places(membership: current_membership) }
    end
  end

  def new
    # With crew on the simple screens, counts start blind (ADR-033): they count what's there.
    @form = Counts::Create.new(name: StockCount.default_name, scope_kind: params[:scope_kind] || (params[:location_id] ? "locations" : "everything"),
                               blind: current_organization.crew_in_use?)
    @form.location_ids = Array(params[:location_id])
    @form.item_ids = Array(params[:item_ids])
    @everything_lines = everything_lines
  end

  def create
    @form = Counts::Create.new(params.expect(stock_count: %i[name scope_kind blind due_on notes start_now not_counted_days]))
    @form.organization = current_organization
    @form.actor = current_membership
    selections = params.fetch(:stock_count, {}).permit(location_ids: [], category_ids: [], item_ids: [], assignee_ids: [])
    @form.location_ids = selections[:location_ids]
    @form.category_ids = selections[:category_ids]
    @form.item_ids = selections[:item_ids]
    @form.assignee_ids = selections[:assignee_ids]
    if @form.save
      redirect_to stock_count_path(@form.count), notice: @form.count.in_progress? ? "Counting started." : "Count saved as a draft."
    else
      @everything_lines = everything_lines
      render :new, status: :unprocessable_content
    end
  end

  # The counting workspace (draft / in progress). Review and summary have their own screens.
  def show
    return redirect_to(review_stock_count_path(@count)) if @count.in_review? || @count.final?
    @counter = @count.counter?(current_membership)
    @approver = can?("counts.approve")
    @locations = count_locations
    @location = @locations.find { |l| l.id == params[:location_id].to_i } if params[:location_id].present?
    @location ||= @locations.first if @locations.size == 1 # one place to count: scanning works immediately
    # Otherwise where this person last counted, unless they chose All locations (location_id=all).
    @location ||= last_counted_place if @counter && @count.in_progress? && params[:location_id].blank?
    lines = @count.lines.includes(:lot, location: [], item: [ :unit, :item_packs, { photos_attachments: :blob } ]).joins(:item, :location)
    lines = lines.where(location_id: Location.subtree_of(@location).select(:id)) if @location
    lines = lines.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
    lines = lines.merge(Item.search(params[:q])) if params[:q].present?
    lines = case params[:filter]
    when "todo" then lines.where(status: %w[pending recount])
    when "counted" then lines.where(status: "counted")
    else lines
    end
    # Each aisle's shelves together, in the order they were set up (the walk), then by name.
    @page = Paginator.new(lines.order(Arel.sql("stock_count_lines.status = 'counted'"), Arel.sql("locations.ancestor_ids || ARRAY[locations.id]"), "items.name"),
                          page: params[:page], per: LINES_PER_PAGE)
    # Counting at a location: lines there need only its name, lines inside it the rest of the path.
    @paths = Location.path_names(@page.records.map(&:location)).to_h do |id, path|
      [ id, @location ? (id == @location.id ? @location.name : path.delete_prefix("#{@location.path_name} › ")) : path ]
    end
    @remaining = @count.lines_count - @count.counted_lines_count
    response.headers["X-Offline-Cacheable"] = "1" if @count.in_progress? && @counter
  end

  # Lines + barcodes for resolving scans on the device while offline, and what the counting screen shows of each line,
  # to draw any tab, place or search of the count there with no connection (count_session_controller.js).
  def snapshot
    raise Authorization::NotAuthorized unless @count.counter?(current_membership)
    lines = @count.lines.includes(:lot, :location, item: %i[unit item_barcodes item_packs])
    lines = lines.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
    lines = lines.to_a
    data = Api::V1::Serializers.stock_count(@count, current_membership, lines:)
    paths = Location.path_names(lines.map(&:location).uniq)
    by_id = lines.index_by(&:id)
    data[:lines].each do |json|
      line = by_id[json[:id]]
      item = line.item
      json.merge!(location_path: paths[line.location_id], location_ancestor_ids: line.location.ancestor_ids, lot_number: line.lot&.number,
                  added: line.added_during_count?, sku: item.sku, unit: item.unit_label, equipment: item.equipment?, track_lots: item.track_lots?,
                  serialized: item.serialized?, decimal_places: item.decimal_places)
      json[:packs].each { |pack| pack[:label] = "#{pack[:name]} (#{helpers.qty(pack[:quantity], item)})" }
    end
    render json: data
  end

  def start
    Counts::Start.call(count: @count, actor: current_membership)
    redirect_to stock_count_path(@count), notice: "Counting started.", status: :see_other
  end

  def submit
    Counts::Workflow.submit!(count: @count, actor: current_membership)
    redirect_to finished_stock_count_path(@count), status: :see_other
  end

  # After "Done counting" (design direction D): what this person counted and how long it took, and the differences in
  # plain words for those allowed to see expected quantities. Someone who approves counts goes on to review from here.
  def finished
    return redirect_to(stock_count_path(@count)) unless @count.in_review? || @count.completed?
    @approver = can?("counts.approve")
    @show_expected = !@count.blind? || @approver
    mine = @count.entries.where(user: current_user)
    my_lines = mine.distinct.pluck(:stock_count_line_id).to_set
    @counted_by_me = my_lines.size
    first, last = mine.pick(Arel.sql("MIN(recorded_at)"), Arel.sql("MAX(recorded_at)"))
    @minutes = first && last ? [ ((last - first) / 60.0).ceil, 1 ].max : nil
    return unless @show_expected
    rows = Counts::Analysis.for(@count).with_variance
    rows = rows.select { |r| current_membership.location_permitted?(r.line.location) } if current_membership.restricted_to_locations?
    # The receipt is this person's: the differences in what they counted, so its numbers add up. Others' are counted
    # underneath, and all of them are on review.
    mine_rows, others = rows.partition { |r| my_lines.include?(r.line.id) }
    @differences = mine_rows.sort_by { |r| -r.variance.abs }
    @others_differences = others.size
  end

  def void
    Counts::Workflow.void!(count: @count, actor: current_membership, reason: params[:reason])
    redirect_to stock_counts_path, notice: "Count cancelled. Stock wasn't changed.", status: :see_other
  end

  def review
    return redirect_to(stock_count_path(@count)) if @count.draft? || @count.in_progress? && !can?("counts.approve")
    @approver = can?("counts.approve")
    @analysis = Counts::Analysis.for(@count)
    rows = @analysis.rows
    rows = rows.select { |r| current_membership.location_permitted?(r.line.location) } if current_membership.restricted_to_locations?
    @filter = params[:filter].presence_in(%w[attention variances uncounted all]) || (@count.in_review? ? "attention" : "variances")
    rows = case @filter
    when "attention" then rows.select(&:needs_attention?)
    when "variances" then rows.select(&:variance?)
    when "uncounted" then rows.reject(&:counted?)
    else rows
    end
    if (@query = params[:q].to_s.strip.downcase.presence)
      rows = rows.select { |r| r.line.item.name.downcase.include?(@query) || r.line.item.sku.to_s.downcase.include?(@query) }
    end
    # A full count can have tens of thousands of lines: a page at a time.
    @page = Paginator.new(rows, page: params[:page], per: 100)
    @rows = @page.records
    @summary = @analysis.summary
    # Blind counts: only people who can approve see expected quantities, even after submission.
    @show_expected = !@count.blind? || @approver
    # Items whose counts are often off (ADR-079), for the people who see the differences.
    @often_off = @show_expected ? Counts::OftenOff.new(current_organization, item_ids: @rows.map { |r| r.line.item_id }.uniq).item_ids.to_set : Set.new
  end

  def complete
    Counts::Complete.call(count: @count, actor: current_membership, uncounted_policy: params[:uncounted_policy], note: params[:note])
    redirect_to review_stock_count_path(@count), notice: "Count completed. Stock was updated.", status: :see_other
  end

  def report
    authorize!("reports.view")
    analysis = Counts::Analysis.for(@count)
    show_expected = !@count.blind? || can?("counts.approve") || @count.completed?
    respond_to do |format|
      format.csv do
        send_data Counts::Report.csv(@count, analysis, show_expected:), filename: "#{@count.reference}.csv", type: "text/csv"
      end
      format.pdf do
        send_data Counts::Report.pdf(@count, analysis, show_expected:), filename: "#{@count.reference}.pdf", type: "application/pdf", disposition: "inline"
      end
    end
  end

  def edit; end

  def update
    attrs = params.expect(stock_count: %i[name due_on notes])
    if @count.update(attrs)
      redirect_to stock_count_path(@count), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    raise Counts::Error, "Only drafts can be deleted — cancel it instead" unless @count.draft?
    @count.destroy!
    redirect_to stock_counts_path, notice: "Draft deleted.", status: :see_other
  end

  private

  def set_count
    @count = visible_counts.find(params[:id])
  end

  # Counters see counts assigned to them (or unassigned ones); managers and approvers see all.
  # How counting is going (stock_counts/_overview): the last count, freshness once something has been counted (before
  # that everything is "never counted"), and the next schedule.
  def counting_overview(visible)
    last = visible.where(status: "completed").order(completed_at: :desc).includes(:completed_by).first
    next_scheduled = current_organization.count_templates.where(active: true).order(:next_run_on).first if can?("counts.manage")
    return unless last || next_scheduled
    { last_completed: last, freshness: (Counts::Freshness.new(current_organization, membership: current_membership) if last),
      stale_days: Counts::Freshness::STALE_DAYS, next_scheduled: }
  end

  def visible_counts
    raise Authorization::NotAuthorized unless %w[counts.manage counts.approve counts.perform reports.view].any? { |p| can?(p) }
    current_organization.stock_counts.visible_to(current_membership)
  end

  def count_locations = @count.countable_locations(current_membership)

  RECENT_COUNTS = 5

  # The place of this person's last entry (or code kept to name) in this count, else in the few counts started just
  # before it, if that place is part of this one: picking up where they left off, or at their usual shelf.
  def last_counted_place
    by_id = @locations.index_by(&:id)
    return if by_id.size < 2
    earlier = current_organization.stock_counts.where.not(id: @count.id).where(started_at: ..@count.started_at, status: %w[in_progress in_review completed])
                                  .order(started_at: :desc).limit(RECENT_COUNTS).ids
    [ [ @count.id ], earlier ].each do |count_ids|
      next if count_ids.empty?
      entry = StockCountEntry.where(organization: current_organization, stock_count_id: count_ids, user: current_user).joins(:line)
                             .where(stock_count_lines: { location_id: by_id.keys }).order(created_at: :desc).pick(:created_at, "stock_count_lines.location_id")
      scan = StockCountUnknownScan.where(organization: current_organization, stock_count_id: count_ids, user: current_user, location_id: by_id.keys)
                                  .order(created_at: :desc).pick(:created_at, :location_id)
      last = [ entry, scan ].compact.max_by(&:first)
      return by_id[last.last] if last
    end
    nil
  end

  def count_error(exception)
    redirect_back fallback_location: stock_count_path(@count), alert: exception.message, status: :see_other
  end

  # How many lines an "Everything" count would have (stock that isn't zero, where this person counts).
  def everything_lines
    levels = StockLevel.where(organization_id: current_organization.id).where.not(quantity: 0).joins(:item, :location)
                       .where(items: { archived_at: nil }, locations: { archived_at: nil })
    levels = levels.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
    levels.count
  end
end
