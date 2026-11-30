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

  private

  def set_template = @template = current_organization.count_templates.find(params[:id])

  def template_params
    permitted = params.expect(count_template: [ :name, :frequency, :interval, :next_run_on, :blind, :cycle_size, :active, { location_ids: [], assignee_user_ids: [] } ])
    location_ids = current_organization.locations.where(id: Array(permitted.delete(:location_ids)).compact_blank).pluck(:id)
    permitted[:scope] = location_ids.any? ? { "location_ids" => location_ids } : {}
    permitted[:count_type] = location_ids.any? ? "partial" : "full"
    permitted[:assignee_user_ids] = current_organization.memberships.active.where(user_id: Array(permitted[:assignee_user_ids]).compact_blank).pluck(:user_id)
    permitted[:cycle_size] = permitted[:cycle_size].presence
    permitted
  end
end
