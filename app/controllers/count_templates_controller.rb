class CountTemplatesController < ApplicationController
  before_action -> { authorize!("counts.manage") }
  before_action :set_template, only: %i[edit update destroy]

  def index = @templates = current_organization.count_templates.order(:next_run_on)
  def new = @template = current_organization.count_templates.build(next_run_on: Date.tomorrow, frequency: "monthly", interval: 1,
                                                                      blind: current_organization.crew_in_use?)
  def edit; end

  def create
    @template = current_organization.count_templates.build(template_params.merge(created_by: current_user))
    if @template.save
      redirect_to count_templates_path, notice: "Schedule saved."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @template.update(template_params)
      redirect_to count_templates_path, notice: "Schedule saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @template.destroy!
    redirect_to count_templates_path, notice: "Schedule deleted.", status: :see_other
  end

  # Count them every week (ADR-079): items often off what was expected join one weekly schedule of just them, made the
  # first time and added to after that.
  def often_off
    ids = current_organization.items.active.where(id: Array(params[:item_ids]).compact_blank).pluck(:id)
    return redirect_to(stock_counts_path, alert: "Choose the items to count.", status: :see_other) if ids.empty?
    template = current_organization.count_templates.where("scope->>'often_off' = 'true'").first
    if template
      added = ids - template.scope_item_ids
      template.update!(scope: template.scope.merge("item_ids" => (template.scope_item_ids | ids)), active: true)
    else
      added = ids
      template = current_organization.count_templates.create!(
        name: "Often off", frequency: "weekly", interval: 1, next_run_on: current_organization.zone.today + 1, count_type: "partial",
        scope: { "item_ids" => ids, "often_off" => true }, blind: current_organization.crew_in_use?, created_by: current_user
      )
    end
    next_on = template.next_run_on.to_fs(:long)
    notice = added.any? ? "#{helpers.pluralize(added.size, 'item')} added to #{template.name}: counted every week, next on #{next_on}." : "Already counted every week in #{template.name}, next on #{next_on}."
    redirect_to count_templates_path, notice:, status: :see_other
  end

  private

  def set_template = @template = current_organization.count_templates.find(params[:id])

  def template_params
    permitted = params.expect(count_template: [ :name, :frequency, :interval, :next_run_on, :blind, :cycle_size, :active, { location_ids: [], assignee_user_ids: [] } ])
    location_ids = current_organization.locations.where(id: Array(permitted.delete(:location_ids)).compact_blank).pluck(:id)
    # A schedule of chosen items (Count them every week, ADR-079) keeps its items; the form only chooses places.
    kept = @template&.scope.to_h.slice("item_ids", "often_off")
    permitted[:scope] = (location_ids.any? ? { "location_ids" => location_ids } : {}).merge(kept.to_h)
    permitted[:count_type] = location_ids.any? || kept.present? ? "partial" : "full"
    permitted[:assignee_user_ids] = current_organization.memberships.active.where(user_id: Array(permitted[:assignee_user_ids]).compact_blank).pluck(:user_id)
    permitted[:cycle_size] = permitted[:cycle_size].presence
    permitted
  end
end
