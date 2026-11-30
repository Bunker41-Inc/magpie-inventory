# Report catalog. Each report is a small class: declared columns + a query.
# The same definitions drive the on-screen preview and CSV/XLSX/PDF exports.
module Reports
  Column = Data.define(:key, :label, :type, :cost) do
    def initialize(key:, label:, type: :text, cost: false) = super
  end

  def self.registry
    {
      "inventory_summary" => InventorySummary, "valuation" => Valuation, "low_stock" => LowStock,
      "movements" => Movements, "transfers" => Transfers, "count_variance" => CountVariance, "count_accuracy" => CountAccuracy, "accuracy_trend" => AccuracyTrend,
      "user_activity" => UserActivity, "audit_log" => AuditLog, "locations" => LocationSummary, "purchase_orders" => PurchaseOrdersReport,
      "checkouts" => CheckoutsReport, "jobs" => JobsReport, "usage" => Usage, "waste" => Waste
    }
  end

  def self.find(key) = registry[key.to_s]
  def self.keys = registry.keys
end
