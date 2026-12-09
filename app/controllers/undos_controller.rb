# Undo in a toast (ADR-076): takes back the change the toast was about (Inventory::Undo) and comes back to the page it
# was on, saying what it put back, or why it couldn't.
class UndosController < ApplicationController
  def create
    message = Inventory::Undo.from_token(params[:token], actor: current_membership).call
    redirect_to back_to, notice: message, status: :see_other
  rescue Inventory::Undo::Refused, Inventory::Ledger::Error, Inventory::AdjustmentApproval::Error, Authorization::NotAuthorized => e
    redirect_to back_to, alert: e.message, status: :see_other
  end

  private

  # Only a page of this site.
  def back_to
    path = params[:return_to].to_s
    path.start_with?("/") && !path.start_with?("//") ? url_from(path) || dashboard_path : dashboard_path
  end
end
