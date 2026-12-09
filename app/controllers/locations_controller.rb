class LocationsController < ApplicationController
  before_action :set_location, only: %i[show edit update destroy archive restore]
  before_action -> { authorize!("locations.manage") }, only: %i[new create edit update destroy archive restore]

  # A tree up to this size opens fully; a larger one starts with only its top
  # level open, and gets a filter and expand/collapse-all.
  EXPANDED_TREE_LIMIT = 15

  def index
    scope = current_membership.visible_locations.active
    @roots = if current_membership.restricted_to_locations?
      allowed = current_membership.allowed_location_ids
      # A permitted location inside another permitted one shows under it, not twice.
      scope.where(id: allowed).ordered.reject { |location| location.ancestor_ids.intersect?(allowed) }
    else
      scope.roots.ordered.to_a
    end
    @item_counts = StockLevel.where(organization: current_organization).nonzero.group(:location_id).distinct.count(:item_id)
    @children = scope.where.not(parent_id: nil).ordered.group_by(&:parent_id)
    @location_count = tree_size(@roots)
    @large_tree = @location_count > EXPANDED_TREE_LIMIT
    @archived = current_membership.visible_locations.archived.order(:name).to_a
  end

  def show
    raise ActiveRecord::RecordNotFound unless current_membership.location_permitted?(@location)
    @children = @location.children.active.ordered
    subtree_ids = @location.subtree.select(:id)
    levels = StockLevel.where(organization: current_organization, location_id: subtree_ids).nonzero
                       .includes(:location, :lot, item: [ :unit, { photos_attachments: :blob } ])
                       .joins(:item).merge(Item.active).order("items.name")
    levels = levels.merge(Item.search(params[:q])) if params[:q].present?
    @page = Paginator.new(levels, page: params[:page])
  end

  def new
    # The type is guessed from the name as it's typed; until then, a neutral one.
    @location = current_organization.locations.build(parent_id: params[:parent_id], kind: params[:parent_id] ? "area" : "building")
  end

  def create
    @location = current_organization.locations.build(location_params)
    authorize!("locations.manage", location: @location.parent) if @location.parent
    # One name per line, ranges spelled out: "Bin 1-12" is twelve places (ADR-073).
    list = Locations::NameList.new(params[:names])
    if list.error
      @location.errors.add(:base, list.error)
      return render(:new, status: :unprocessable_content)
    end
    names = list.names
    return create_several(names) if names.size > 1
    @location.name = names.first if names.one? && @location.name.blank?
    @location.kind = Location.guess_kind(@location.name, parent: @location.parent) if params[:kind_chosen].blank? && @location.name.present?
    if @location.save
      AuditEvent.record("location.created", auditable: @location, data: { name: @location.name })
      # Building out a place (bins in a warehouse): back to it, ready for the next one.
      if (parent = @location.parent)
        redirect_to location_path(parent), notice: "#{@location.name} added inside #{helpers.location_short_label(parent)}."
      else
        redirect_to location_path(@location), notice: "#{@location.name} added."
      end
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    new_parent_id = location_params[:parent_id].presence&.to_i
    @location.assign_attributes(location_params.except(:parent_id))
    saved = Location.transaction do
      @location.save!
      @location.move_to!(new_parent_id && current_organization.locations.find(new_parent_id)) if new_parent_id != @location.parent_id
      true
    rescue ActiveRecord::RecordInvalid
      raise ActiveRecord::Rollback
    end
    if saved
      AuditEvent.record_changes("location.updated", @location)
      redirect_to location_path(@location), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def archive
    if @location.update(archived_at: Time.current)
      AuditEvent.record("location.archived", auditable: @location)
      redirect_to locations_path, notice: "#{@location.name} archived. You can bring it back from Archived places below.", status: :see_other
    else
      redirect_to location_path(@location), alert: @location.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def restore
    @location.restore!
    AuditEvent.record("location.restored", auditable: @location)
    redirect_to location_path(@location), notice: "#{@location.name} is back in your locations.", status: :see_other
  end

  def destroy
    if @location.stock_levels.exists? || @location.children.exists? || StockMovement.where(organization: current_organization, location: @location).exists?
      redirect_to location_path(@location), alert: "Locations with history or sub-locations can't be deleted. Archive it instead.", status: :see_other
    else
      @location.destroy!
      AuditEvent.record("location.deleted", data: { name: @location.name })
      redirect_to locations_path, notice: "Deleted.", status: :see_other
    end
  end

  private

  def tree_size(locations) = locations.sum { |location| 1 + tree_size(Array(@children[location.id])) }

  def set_location
    @location = current_organization.locations.find(params[:id])
  end

  def location_params
    params.expect(location: %i[name kind parent_id description address])
  end

  # "Shelf A1 / Shelf A2 / …": all or none, each with the parent, and the type that was
  # chosen or one guessed from its own name.
  def create_several(names)
    parent = @location.parent
    kind = params[:kind_chosen].present? ? @location.kind : nil
    created = Location.transaction do
      names.map do |name|
        current_organization.locations.create!(name:, parent:, kind: kind || Location.guess_kind(name, parent:),
                                               description: @location.description, address: @location.address)
      end
    end
    created.each { |l| AuditEvent.record("location.created", auditable: l, data: { name: l.name }) }
    notice = "#{helpers.pluralize(created.size, 'location')} added#{" inside #{helpers.location_short_label(parent)}" if parent}."
    redirect_to(parent ? location_path(parent) : locations_path, notice:)
  rescue ActiveRecord::RecordInvalid => e
    @location.errors.add(:base, "“#{e.record.name}”: #{e.record.errors.full_messages.to_sentence}. Nothing was added.")
    render :new, status: :unprocessable_content
  end
end
