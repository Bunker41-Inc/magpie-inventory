class CheckoutsController < ApplicationController
  requires_feature :checkouts

  def index
    @tab = params[:tab].presence_in(%w[out overdue returned]) || "out"
    scope = current_organization.checkouts.includes(:item, :person, :job, :location, :item_unit)
    scope = case @tab
    when "overdue" then scope.overdue.order(:due_at)
    when "returned" then scope.where(status: %w[returned lost]).order(returned_at: :desc)
    else scope.open.order(Arel.sql("due_at ASC NULLS LAST"))
    end
    scope = scope.where(item_id: params[:item_id]) if params[:item_id].present?
    @page = Paginator.new(scope, page: params[:page])
    @counts = { out: current_organization.checkouts.open.count, overdue: current_organization.checkouts.overdue.count }
    response.headers["X-Offline-Cacheable"] = "1" # with each open one and its check-in, kept for offline use (ADR-053)
  end

  def show
    @checkout = current_organization.checkouts.find(params[:id])
    @returns = @checkout.returns.includes(:location, :returned_by).order(:created_at)
    response.headers["X-Offline-Cacheable"] = "1" if @checkout.open?
  end

  def new
    authorize!("checkouts.manage")
    offline_screen!("checkout", **offline_checkout)
    @item = current_organization.items.active.find_by(id: params[:item_id])
    return render(:pick_item) unless @item
    @form = Checkouts::CheckOut.new(due_at: current_organization.checkout_default_days.days.from_now.end_of_day)
    load_form_context
  end

  def create
    authorize!("checkouts.manage")
    @item = current_organization.items.active.find(params[:item_id])
    @form = Checkouts::CheckOut.new(params.expect(checkout: %i[quantity due_at condition_out notes]))
    load_form_context
    @form.organization = current_organization
    @form.actor = current_membership
    @form.item = @item
    @form.location = @location
    @form.item_unit = @item.item_units.find_by(id: params[:item_unit_id]) if @item.serialized?
    @form.lot = @lot
    @form.person = resolve_person
    @form.job = current_organization.jobs.open.find_by(id: params[:job_id]) if params[:job_id].present?
    @form.idempotency_key = idempotency_key_param("checkout")
    if @form.save
      redirect_to checkout_path(@form.checkout), notice: "#{@item.name} checked out to #{@form.checkout.holder_name}."
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def load_form_context
    @levels = @item.stock_levels.where.not(quantity: 0).where(location_id: current_membership.visible_locations.select(:id)).includes(:location, :lot)
    @location = current_membership.visible_locations.find_by(id: params[:location_id]) || @levels.max_by(&:quantity)&.location
    @people = current_organization.people.active.ordered
    @members = current_organization.memberships.active.includes(:user).map(&:user).sort_by(&:name)
    @jobs = current_organization.feature?("jobs") ? current_organization.jobs.open.order(:name) : Job.none
    @units = @item.serialized? && @location ? @item.item_units.in_stock.where(location: @location) : []
    # Lots here, first to expire first, as when moving stock.
    @lot_levels = @item.track_lots? ? @levels.select { |l| l.location_id == @location&.id && l.lot && l.quantity.positive? }
                                             .sort_by { |l| [ l.lot.expires_on ? 0 : 1, l.lot.expires_on || Date.current, l.lot.number ] } : []
    @lot = @lot_levels.find { |l| l.lot_id.to_s == params[:lot_id].to_s }&.lot || @lot_levels.first&.lot
  end

  # What checking out offline needs that the device doesn't keep (ADR-053): who it can go to, jobs, the due date.
  def offline_checkout
    people = current_organization.people.active.ordered.map { |p| [ "person:#{p.id}", p.name ] }
    members = current_organization.memberships.active.includes(:user).map(&:user).sort_by(&:name).map { |u| [ "user:#{u.id}", "#{u.name} (team)" ] }
    jobs = current_organization.feature?("jobs") ? current_organization.jobs.open.order(:name).map { |j| [ j.id, "#{j.reference} · #{j.name}" ] } : []
    { places: current_membership.visible_locations.active.ordered.select { |l| can?("checkouts.manage", location: l) }.map(&:id),
      holders: members + people, jobs:, due_on: current_organization.checkout_default_days.days.from_now.to_date.iso8601 }
  end

  # "person:12" (contact) or "user:5" (team member, gets a person row on first use).
  def resolve_person
    kind, id = params[:holder].to_s.split(":")
    case kind
    when "person" then current_organization.people.active.find_by(id:)
    when "user" then (user = current_organization.users.find_by(id:)) && Person.for_user(current_organization, user)
    when "new" then params[:new_person_name].present? ? current_organization.people.create!(name: params[:new_person_name].strip) : nil
    end
  end
end
