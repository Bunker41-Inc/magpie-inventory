# Products with sizes, colours or other options (ADR-034): made in one go
# (Items::Variants), shown as a grid of what's in stock where, with starting
# stock typed into the grid and new sizes or colours added later.
class ItemGroupsController < ApplicationController
  before_action -> { authorize!("items.manage") }, only: %i[new create edit update values]
  before_action :set_group, only: %i[show edit update stock values]

  def new
    @form = Items::Variants.new(options: [ { "name" => "Size" }, { "name" => "Colour" } ], shared: { "folder_id" => params[:folder_id] })
  end

  def create
    @form = Items::Variants.new(organization: current_organization, actor: current_membership, name: params[:name], sku_base: params[:sku_base],
                                options: option_params, shared: shared_params)
    if @form.save
      AuditEvent.record("item_group.created", auditable: @form.group, data: { name: @form.group.name, variants: @form.created.size })
      redirect_to item_group_path(@form.group, stock: 1), notice: "Made #{helpers.pluralize(@form.created.size, 'item')}. Type in what you have, or count them later.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def show
    @locations = current_membership.visible_locations.active.ordered.to_a
    @location = @locations.find { |l| l.id == params[:location_id].to_i }
    @stock_location = @location || busiest_location || current_organization.main_location(current_membership.visible_locations.active) if params[:stock]
    @editing = params[:stock].present? && @stock_location && can?("stock.adjust", location: @stock_location)
    @grid = @group.grid
    @on_hand = @editing ? on_hand(@stock_location, subtree: false) : on_hand(@location)
  end

  def edit; end

  # Renaming renames the variants too: "Tee – M" becomes "Classic tee – M".
  def update
    old = @group.name
    ActiveRecord::Base.transaction do
      @group.update!(name: params.expect(item_group: [ :name ])[:name].to_s.strip)
      @group.items.each do |item|
        item.update!(name: item.name.sub(/\A#{Regexp.escape(old)}#{Items::Variants::SEPARATOR}/, "#{@group.name}#{Items::Variants::SEPARATOR}"))
      end
    end
    redirect_to item_group_path(@group), notice: "Renamed.", status: :see_other
  rescue ActiveRecord::RecordInvalid => e
    @group.name = old if @group.errors.empty?
    flash.now[:alert] = e.record.errors.full_messages.to_sentence
    render :edit, status: :unprocessable_content
  end

  # The grid's numbers for one place: each changed one is a "set to" with a
  # note, through Inventory::Adjustment (approvals and lots apply).
  def stock
    location = current_membership.visible_locations.active.find(params[:location_id])
    authorize!("stock.adjust", location:)
    key = idempotency_key_param("variant-stock")
    current = on_hand(location, subtree: false)
    changed, problems = 0, []
    @group.active_items.each do |item|
      raw = params.dig(:quantities, item.id.to_s).to_s.strip
      next if raw.empty? || item.serialized? || item.track_lots?
      wanted = Quantity.parse(raw)
      next problems << "#{item.variant_label}: “#{raw}” isn't a number" if wanted.nil? || wanted.negative?
      next if wanted == current.fetch(item.id, BigDecimal(0))
      adjustment = Inventory::Adjustment.new(change: "set", quantity: wanted.to_s("F"), note: "Entered on the size grid",
                                             expected_quantity: current.fetch(item.id, BigDecimal(0)).to_s("F"))
      adjustment.assign_attributes(organization: current_organization, actor: current_membership, item:, location:, idempotency_key: "#{key}:#{item.id}")
      adjustment.save ? changed += 1 : problems << "#{item.variant_label}: #{adjustment.errors.full_messages.to_sentence}"
    end
    flash[:alert] = problems.to_sentence if problems.any?
    flash[:notice] = "#{helpers.pluralize(changed, 'number')} saved at #{location.name}." if changed.positive? || problems.empty?
    redirect_to item_group_path(@group, location_id: location.id), status: :see_other
  end

  def values
    option = params[:option].to_s
    made = Items::Variants.add_values(group: @group, option:, values: Items::Variants.parse_values(params[:values]), actor: current_membership)
    redirect_to item_group_path(@group), notice: (made.any? ? "Added #{helpers.pluralize(made.size, 'item')}." : "Those are already here."), status: :see_other
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    redirect_to item_group_path(@group), alert: (e.respond_to?(:record) ? e.record.errors.full_messages.to_sentence : e.message), status: :see_other
  end

  private

  def set_group = @group = current_organization.item_groups.includes(:items).find(params[:id])

  # Typing stock in starts where most of this product already is.
  def busiest_location
    id = StockLevel.where(organization: current_organization, item_id: @group.items.map(&:id), location_id: @locations.map(&:id))
                   .group(:location_id).order(Arel.sql("SUM(quantity) DESC")).limit(1).pluck(:location_id).first
    @locations.find { |l| l.id == id && can?("stock.adjust", location: l) }
  end

  # Stock per variant at a place (and inside it), or everywhere this person can see.
  def on_hand(location, subtree: true)
    ids = if location then subtree ? Location.subtree_of(location).pluck(:id) : [ location.id ]
    else current_membership.visible_locations.pluck(:id)
    end
    StockLevel.where(organization: current_organization, item_id: @group.items.map(&:id), location_id: ids).group(:item_id).sum(:quantity)
  end

  def option_params
    (1..ItemGroup::MAX_OPTIONS).map { |i| { "name" => params[:"option_#{i}_name"], "values" => params[:"option_#{i}_values"] } }
  end

  def shared_params
    attrs = params.permit(:folder_id, :category_id, :unit_id, :vendor_id, :cost, :price, :min_quantity).to_h.compact_blank
    { "folder_id" => current_organization.folders, "category_id" => current_organization.categories,
      "unit_id" => current_organization.units, "vendor_id" => current_organization.vendors }.each do |key, scope|
      attrs.delete(key) if attrs[key] && !scope.exists?(id: attrs[key])
    end
    %w[cost price min_quantity].each { |k| attrs[k] = Quantity.parse(attrs[k].to_s)&.to_s("F") if attrs[k] }
    attrs.compact
  end
end
