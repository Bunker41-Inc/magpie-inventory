class SavedReportsController < ApplicationController
  before_action -> { authorize!("reports.view") }

  def create
    saved = current_organization.saved_reports.create!(user: current_user, report_key: params[:report_key], name: params[:name].presence || "Saved report",
                                                       filters: params.permit(filters: Reports::Base::FILTERS)[:filters].to_h.compact_blank,
                                                       shared: params[:shared] == "1")
    redirect_to helpers.report_page_path(saved.report_key, saved: saved.id), notice: "Saved.", status: :see_other
  end

  def destroy
    current_organization.saved_reports.where(user: current_user).find(params[:id]).destroy!
    redirect_to reports_path, notice: "Removed.", status: :see_other
  end
end
