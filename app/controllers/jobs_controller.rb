class JobsController < ApplicationController
  requires_feature :jobs
  before_action -> { authorize!("jobs.manage") }, except: %i[index show]
  before_action :set_job, only: %i[show edit update destroy]

  def index
    @status = params[:status].presence_in(Job::STATUSES.keys)
    scope = current_organization.jobs.includes(:location)
    scope = @status ? scope.where(status: @status) : scope.open
    @page = Paginator.new(scope.recent, page: params[:page])
  end

  def show
    @reservations = @job.reservations.active.includes(:item, :location)
    @checkouts = @job.checkouts.includes(:item, :location).recent
    @movements = @job.movements.includes(:item, :location, stock_transaction: :user).order(created_at: :desc).limit(50)
    @consumption = @job.consumption
    @pick_lists = @job.pick_lists.recent
  end

  def new = @job = current_organization.jobs.build(status: "planned", starts_on: Date.current)
  def edit; end

  def create
    @job = current_organization.jobs.build(job_params.merge(created_by: current_user))
    if @job.save
      AuditEvent.record("job.created", auditable: @job)
      redirect_to job_path(@job), notice: "Job created."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @job.update(job_params)
      @job.reservations.active.update_all(status: "released", updated_at: Time.current) unless @job.open?
      AuditEvent.record_changes("job.updated", @job)
      redirect_to job_path(@job), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @job.stock_transactions.exists? || @job.checkouts.exists?
      redirect_to job_path(@job), alert: "Jobs with stock history can't be deleted. Mark it completed or cancelled.", status: :see_other
    else
      @job.destroy!
      redirect_to jobs_path, notice: "Job deleted.", status: :see_other
    end
  end

  private

  def set_job = @job = current_organization.jobs.find(params[:id])
  def job_params = params.expect(job: %i[name client_name location_id status starts_on ends_on notes vehicle vin])
end
