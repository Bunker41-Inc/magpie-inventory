class ItemsController < ApplicationController
  before_action :set_item, only: %i[show edit update destroy duplicate archive restore favorite unfavorite history]
  before_action -> { authorize!("items.manage") }, only: %i[new create edit update destroy duplicate duplicates archive restore bulk]

  SORTS = {
    "name" => { name: :asc, id: :asc },
    "-quantity" => { quantity_on_hand: :desc, id: :asc },
    "quantity" => { quantity_on_hand: :asc, id: :asc },
    "-updated" => { updated_at: :desc, id: :desc },
    "number" => { number: :asc },
    "runs_out" => nil # soonest first, from how fast each is used (Inventory::Forecast, ADR-078)
  }.freeze
  # Items › Filter › Runs out (ADR-078): within so many days at the rate it's used, or before more could arrive.
  RUNS_OUT = { "7" => "Within 7 days", "14" => "Within 14 days", "30" => "Within 30 days", "delivery" => "Before more could arrive" }.freeze

  def index
    @filters = filter_params
    @category = current_organization.categories.find(@filters[:category]) if @filters[:category].present?
    @location = current_membership.visible_locations.find(@filters[:location]) if @filters[:location].present?
    scope = filtered_items(current_organization.items.active)
    if browsing_categories?
      # The categories at the open category's level stay on screen, the open
      # one marked, so you can switch between them. The categories inside it
      # show below them.
      @category_row = current_organization.categories.active.where(parent_id: @category&.parent_id).ordered
      @subcategories = @category ? @category.children.active.ordered : Category.none
    end
    scope = @filters[:sort] == "runs_out" ? Inventory::Forecast.order_by_runs_out(scope) : scope.order(SORTS[@filters[:sort]] || SORTS["name"])
    @page = Paginator.new(scope.includes(:unit, :category, photos_attachments: :blob), page: params[:page])
    # Each row's stock badge, what's on order (ADR-074) and when it runs out (ADR-078), for this page only.
    ids = @page.records.map(&:id)
    @stock_groups = stock_health.groups_for(ids)
    @on_order = Purchasing::OnOrder.new(current_organization).entries(ids)
    @outlooks = forecast.outlooks(@page.records)
    @view = %w[grid list].include?(params[:view]) ? params[:view] : (current_user.preferences["items_view"] || "list")
    current_user.update_column(:preferences, current_user.preferences.merge("items_view" => @view)) if params[:view].present?
    # Kept for offline use: drawn there from what the device keeps, for any search or category (ADR-048).
    response.headers["X-Offline-Cacheable"] = "1"
  end

  def archived
    @page = Paginator.new(current_organization.items.archived.includes(:unit).order(archived_at: :desc), page: params[:page])
  end

  def show
    # Kept once for every item, to draw any of them offline (ADR-048). The service worker fetching it ahead isn't a view.
    response.headers["X-Offline-Shell"] = "1" if @item.active?
    RecentView.track!(user: current_user, item: @item) unless request.headers["X-Offline-Warm"]
    levels = @item.stock_levels.includes(:location, :lot).where.not(quantity: 0)
    levels = levels.where(location_id: current_membership.visible_locations.select(:id)) if current_membership.restricted_to_locations?
    @levels = levels.sort_by { |l| [ l.location.path_name, l.lot&.number.to_s ] }
    @movements = @item.stock_movements.includes(:location, :lot, :item_unit, stock_transaction: :user).recent.limit(10)
    @custom_fields = current_organization.custom_field_definitions.active.ordered
    @pending_requests = @item.adjustment_requests.pending.visible_to(current_membership).includes(:location, :requested_by).order(:created_at)
    # What's on order and whether it covers the shortfall (ADR-074): "On the way", not a red "Out of stock".
    @on_order = Purchasing::OnOrder.new(current_organization).entries([ @item.id ])[@item.id] || []
    @stock_group = Items::Health.new(current_organization, membership: current_membership).group_of(@item) if @item.active?
    @often_off = Counts::OftenOff.new(current_organization, item_ids: [ @item.id ]).for(@item) # ADR-079
    load_minimums
    load_forecast
  end

  def history
    @page = Paginator.new(@item.stock_movements.includes(:location, :lot, :item_unit, stock_transaction: :user).recent, page: params[:page])
    @audit = current_organization.audit_events.where(auditable: @item).includes(:user).recent.limit(50)
  end

  def new
    source = current_organization.items.find_by(id: params[:from]) if params[:from].present?
    @item = source ? source.duplicate : current_organization.items.build(item_type: current_organization.use_case == "tools_equipment" ? "equipment" : "consumable",
                                                                         category_id: params[:category_id], name: params[:name])
    @barcode = params[:barcode]
    @location = default_location
    offline_screen!("item-new", **offline_item_form)
  end

  # Items already kept that the one being added would repeat, for Add item's warning as it's filled in (ADR-073).
  def duplicates
    fields = %i[name sku barcode vendor_sku part_numbers]
    found = Items::Duplicates.new(current_organization, **params.slice(*fields).permit(*fields).to_h.symbolize_keys)
    @matches = found.matches
    @places = Items::MainPlaces.for(@matches.map(&:item), membership: current_membership)
    render partial: "items/duplicates", locals: { matches: @matches, places: @places }
  end

  def create
    @location = current_membership.visible_locations.find_by(id: params[:location_id]) if params[:location_id].present?
    session[:last_item_location_id] = @location.id if @location
    result = Items::Create.call(
      organization: current_organization, actor: current_membership, attributes: with_new_vendor(item_params),
      initial_quantity: params[:initial_quantity], location: @location, barcode: params[:barcode],
      idempotency_key: idempotency_key_param("item-create"),
      pack: { name: params[:pack_name], quantity: params[:pack_quantity] }, quantity_in_packs: params[:quantity_in_packs] == "1"
    )
    @item = result.item
    if result.success?
      notice = "#{@item.name} added."
      notice += " Its starting stock is waiting for approval (#{result.adjustment_request.reference})." if result.adjustment_request
      redirect_to item_path(@item), notice:
    else
      @barcode = params[:barcode]
      render :new, status: :unprocessable_content
    end
  end

  def edit
    offline_screen!("item-edit", shell: true, **offline_item_form) if @item.active?
  end

  # Photos and files are added/removed on the item page (ItemPhotosController)
  # so editing details never replaces existing attachments.
  def update
    @item.assign_attributes(with_new_vendor(item_params.except(:photos, :attachments)))
    if @item.save
      AuditEvent.record_changes("item.updated", @item)
      redirect_to item_path(@item), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def duplicate
    copies = params[:copies].to_i.clamp(1, 30)
    # One copy: a filled-in new item form, so quantity and location go in before it's saved.
    return redirect_to(new_item_path(from: @item.id)) if copies == 1
    created = Item.transaction do
      Array.new(copies) do |i|
        copy = @item.duplicate(name: copies == 1 ? nil : "#{@item.name} (copy #{i + 1})")
        copy.created_by = current_user
        copy.save!
        copy
      end
    end
    AuditEvent.record("item.duplicated", auditable: @item, data: { copies: created.map(&:id) })
    redirect_to items_path, notice: "#{copies} copies created."
  end

  def archive
    @item.archive!
    AuditEvent.record("item.archived", auditable: @item)
    redirect_to items_path, notice: "#{@item.name} archived. You can restore it from Archived items.", status: :see_other
  end

  def restore
    @item.restore!
    AuditEvent.record("item.restored", auditable: @item)
    redirect_to item_path(@item), notice: "#{@item.name} restored.", status: :see_other
  end

  # Items are archived, never hard-deleted, unless they never held stock.
  def destroy
    if @item.has_movements?
      redirect_to item_path(@item), alert: "Items with stock history can't be deleted. Archive it instead.", status: :see_other
    else
      @item.destroy!
      AuditEvent.record("item.deleted", data: { item_id: @item.id, name: @item.name })
      redirect_to items_path, notice: "#{@item.name} deleted.", status: :see_other
    end
  end

  def favorite
    current_organization.favorites.find_or_create_by!(user: current_user, item: @item)
    respond_to_favorite
  end

  def unfavorite
    current_organization.favorites.where(user: current_user, item: @item).delete_all
    respond_to_favorite
  end

  # Bulk edit: set category, tags, minimum, vendor; or archive.
  def bulk
    ids = Array(params[:item_ids]).map(&:to_i).uniq.first(1000)
    items = current_organization.items.where(id: ids)
    changes = bulk_params
    updated = 0
    Item.transaction do
      items.find_each do |item|
        if params[:bulk_action] == "archive"
          item.archive!
        else
          item.assign_attributes(changes.except(:add_tags))
          item.tag_names = item.tag_names + changes[:add_tags].to_s.split(",") if changes[:add_tags].present?
          item.save!
        end
        updated += 1
      end
    end
    AuditEvent.record("items.bulk_updated", data: { item_ids: ids, action: params[:bulk_action], changes: changes.to_h })
    redirect_back fallback_location: items_path, notice: "#{updated} #{'item'.pluralize(updated)} updated.", status: :see_other
  rescue ActiveRecord::RecordInvalid => e
    redirect_back fallback_location: items_path, alert: "Couldn't update #{e.record.name}: #{e.record.errors.full_messages.to_sentence}", status: :see_other
  end

  private

  def set_item
    @item = current_organization.items.find(params[:id])
  end

  def browsing_categories? = @filters.except(:category, :sort).values.all?(&:blank?)

  def stock_health = @stock_health ||= Items::Health.new(current_organization, membership: current_membership)
  helper_method :stock_health

  def forecast = @forecast ||= Inventory::Forecast.new(current_organization)

  # What the offline item forms need that the device doesn't keep (ADR-050): units, the places starting stock can go.
  def offline_item_form
    units = current_organization.units.ordered.to_a
    { units: units.map { |u| [ u.id, "#{u.name} (#{u.abbreviation})", u.abbreviation, u.decimal_places ] },
      unit_id: @item&.unit_id || units.find { |u| u.abbreviation == "ea" }&.id || units.first&.id,
      item_type: @item&.item_type || "consumable",
      places: current_membership.visible_locations.active.ordered.select { |l| can?("stock.adjust", location: l) }.map(&:id) }
  end

  def filter_params
    params.permit(:q, :category, :location, :tag, :vendor, :stock, :counted, :type, :sort, :starred, :runs_out).to_h.symbolize_keys
  end

  def filtered_items(scope)
    f = @filters
    if f[:q].present?
      # The Search page's search (ADR-073), so its "See all" shows the same items: a misspelling corrected, said so.
      @search = Items::Search.new(scope, f[:q])
      scope = @search.results
    end
    if @category
      scope = browsing_categories? ? scope.where(category_id: @category.id) : scope.in_category_tree(@category)
    end
    scope = scope.stocked_at(@location) if @location
    scope = scope.tagged(f[:tag]) if f[:tag].present?
    scope = scope.where(vendor_id: f[:vendor]) if f[:vendor].present?
    scope = scope.where(item_type: f[:type]) if Item::TYPES.key?(f[:type])
    scope = scope.where(id: current_organization.favorites.where(user: current_user).select(:item_id)) if f[:starred] == "1"
    scope = case f[:stock]
    when *Items::Health::GROUPS.keys, "at_risk" then stock_health.scope(f[:stock], scope) # at risk: low or out and not on order, as Needs you counts
    when "in" then scope.in_stock
    else scope
    end
    # When it runs out at the rate it's used (ADR-078); "delivery" is Needs you's "will run out before more can arrive".
    scope = case f[:runs_out]
    when "delivery" then scope.where(id: forecast.running_out_before_delivery.map { |s| s.item.id })
    when *RUNS_OUT.keys then Inventory::Forecast.runs_out_within(scope, f[:runs_out].to_i)
    else scope
    end
    # Count freshness (dashboard): least recently counted place, per item.
    if Counts::Freshness::BUCKETS.key?(f[:counted])
      scope = scope.where(id: Counts::Freshness.new(current_organization, membership: current_membership).item_ids(f[:counted]))
    end
    scope
  end

  # Location minimums (ADR-025) the member can see, and the locations they can
  # still add one for. Single-location organizations don't need the section.
  def load_minimums
    @minimums = @item.reorder_levels.current.visible_to(current_membership).with_on_hand.includes(:location).sort_by { |l| l.location.path_name }
    # A place whose shortfall open orders delivering there cover says so, as the item's badge does (ADR-074).
    low = @minimums.select(&:low?)
    incoming = Purchasing::OnOrder.new(current_organization).at_locations(low.map { |l| [ l.item_id, l.location_id ] })
    @covered_minimums = low.select { |l| l.on_hand + incoming[[ l.item_id, l.location_id ]] > l.min_quantity }.map(&:id)
    locations = current_membership.visible_locations.active.to_a
    @show_minimums = @minimums.any? || current_organization.locations.active.count > 1
    taken = @minimums.map(&:location_id)
    @minimum_locations = locations.reject { |l| taken.include?(l.id) || !can?("items.manage", location: l) }.sort_by(&:path_name)
  end

  # How fast it's used, how long it lasts, and the minimums its use suggests, for the item and each of its places with a
  # minimum (ADR-078). A minimum someone set is only suggested over when it's far off.
  def load_forecast
    @outlook = forecast.outlook(@item)
    @place_outlooks = forecast.place_outlooks(@item, @minimums)
    return unless @item.active?
    @suggestion = forecast.suggestion(@item, rate: @outlook.rate, place_minimums: @item.reorder_levels.exists?)
    @place_suggestions = @minimums.filter_map { |level| (s = forecast.place_suggestion(level, @place_outlooks[level.id]&.rate)) && [ level.id, s ] }.to_h
  end

  # Where this person last added an item, so a run of items for Van 2 doesn't
  # go back to the first location each time; otherwise the main place.
  def default_location
    last = current_membership.visible_locations.active.find_by(id: session[:last_item_location_id]) if session[:last_item_location_id]
    last || current_organization.main_location(current_membership.visible_locations)
  end

  # "Or type a new vendor's name": the vendor with that name, added if it's new.
  def with_new_vendor(attributes)
    name = params[:new_vendor_name].to_s.strip
    return attributes if name.blank? || !can?("purchasing.manage")
    vendor = current_organization.vendors.where("lower(name) = ?", name.downcase).first || current_organization.vendors.create!(name: name.first(120))
    attributes.merge(vendor_id: vendor.id)
  end

  def item_params
    permitted = params.expect(item: [
      :name, :description, :sku, :item_type, :category_id, :unit_id, :vendor_id, :vendor_sku, :part_numbers_text,
      :cost, :price, :min_quantity, :reorder_quantity, :notes, :serialized, :track_lots, :track_expiry, :tag_names,
      photos: [], attachments: [], custom_field_values: {}
    ])
    permitted.delete(:photos) if permitted[:photos].is_a?(Array) && permitted[:photos].compact_blank.empty?
    permitted.delete(:attachments) if permitted[:attachments].is_a?(Array) && permitted[:attachments].compact_blank.empty?
    permitted.delete(:serialized) unless current_organization.feature?("serials")
    permitted.delete(:track_lots) unless current_organization.feature?("lots")
    permitted.delete(:track_expiry) unless current_organization.feature?("lots")
    %i[cost price min_quantity reorder_quantity].each { |k| permitted[k] = permitted[k].to_s.delete(",").presence if permitted.key?(k) }
    permitted
  end

  def bulk_params
    params.permit(:category_id, :vendor_id, :min_quantity, :add_tags).to_h.compact_blank.symbolize_keys
  end

  def respond_to_favorite
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(helpers.dom_id(@item, :favorite), partial: "items/favorite", locals: { item: @item }) }
      format.html { redirect_to item_path(@item), status: :see_other }
    end
  end
end
