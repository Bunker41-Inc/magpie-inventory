class JobReservationsController < ApplicationController
  requires_feature :jobs
  before_action -> { authorize!("jobs.manage") }
  before_action :set_job

  def create
    item = current_organization.items.active.find_by(id: params[:item_id])
    return redirect_to(job_path(@job), alert: "Choose an item to reserve.", status: :see_other) unless item
    location = current_membership.visible_locations.find(params[:location_id])
    quantity = Quantity.parse(params[:quantity])
    return redirect_to(job_path(@job), alert: "Enter a quantity to reserve.", status: :see_other) unless quantity&.positive?
    @job.reservations.create!(organization: current_organization, item:, location:, quantity:, created_by: current_user)
    redirect_to job_path(@job), notice: "Reserved #{Quantity.format(quantity, item)} of #{item.name}.", status: :see_other
  end

  def destroy
    @job.reservations.find(params[:id]).update!(status: "released")
    redirect_to job_path(@job), notice: "Reservation released.", status: :see_other
  end

  private

  def set_job = @job = current_organization.jobs.find(params[:job_id])
end
