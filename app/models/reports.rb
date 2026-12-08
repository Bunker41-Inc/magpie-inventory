# Report catalog. Each report is a small class: declared columns + a query.
# The same definitions drive the on-screen preview and CSV/XLSX/PDF exports.
# Six reports about stock and counts, some shown several ways, and one for
# each module that's on (ADR-069).
module Reports
  Column = Data.define(:key, :label, :type, :cost) do
    def initialize(key:, label:, type: :text, cost: false) = super
  end

  # What Reports lists.
  def self.registry
    {
      "inventory_summary" => InventorySummary, "valuation" => Valuation, "low_stock" => LowStock, "movements" => Movements,
      "count_accuracy" => CountAccuracy, "usage" => Usage, "purchase_orders" => PurchaseOrdersReport,
      "checkouts" => CheckoutsReport, "jobs" => JobsReport
    }
  end

  # Kept in Settings › Security & audit instead of Reports (ADR-069).
  def self.audit = { "audit_log" => AuditLog, "user_activity" => UserActivity }

  def self.find(key) = registry[key.to_s] || audit[key.to_s]
  def self.keys = registry.keys + audit.keys
end
