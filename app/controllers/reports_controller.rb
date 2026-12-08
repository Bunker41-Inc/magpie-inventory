class ReportsController < ApplicationController
  include ReportPages
  before_action -> { authorize!("reports.view") }

  # Six reports about stock and counts (ADR-069), then the ones about a module only when it's on (ADR-062).
  CORE = %w[inventory_summary valuation low_stock movements count_accuracy usage].freeze
  MODULES = { "purchase_orders" => "purchasing", "checkouts" => "checkouts", "jobs" => "jobs" }.freeze

  def index
    permitted = Reports.registry.select { |key, klass| can?(klass.permission) && (!MODULES.key?(key) || current_organization.feature?(MODULES[key])) }
    @core = permitted.slice(*CORE)
    @modules = permitted.slice(*MODULES.keys)
    @saved = current_organization.saved_reports.visible_to(current_user).order(:name)
  end

  def show
    show_report(Reports.registry[params[:id]] || raise(ActiveRecord::RecordNotFound))
  end
end
