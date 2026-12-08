# The complete permission vocabulary and the default system roles.
# Permissions are checked server-side in controllers AND inside domain
# operations (e.g. Inventory::Ledger). Hiding a button is never sufficient.
module Permissions
  ALL = {
    "items.manage" => "Create, edit, archive and label items, and organize categories",
    "locations.manage" => "Create, edit and label locations",
    "stock.adjust" => "Add, remove and correct stock",
    "stock.move" => "Move stock between locations",
    "stock.approve_adjustments" => "Approve stock adjustment requests",
    "stock.view_cost" => "See costs and inventory value",
    "counts.perform" => "Count items",
    "counts.manage" => "Create, assign and start counts",
    "counts.approve" => "Review counts and apply adjustments",
    "checkouts.manage" => "Check items out and in",
    "jobs.manage" => "Create and manage jobs",
    "purchasing.manage" => "Create purchase orders and manage vendors",
    "purchasing.approve" => "Approve purchase orders",
    "purchasing.receive" => "Receive purchase orders",
    "picking.perform" => "Pick items on pick lists",
    "picking.manage" => "Create and assign pick lists",
    "reports.view" => "View reports",
    "data.export" => "Export data",
    "data.import" => "Import data",
    "members.manage" => "Invite people and manage roles",
    "settings.manage" => "Manage organization settings and custom fields",
    "billing.manage" => "Manage plan and billing",
    "api.manage" => "Manage API tokens and webhooks",
    "audit.view" => "View the audit log and user activity"
  }.freeze

  KEYS = ALL.keys.freeze

  SYSTEM_ROLES = {
    "owner" => {
      name: "Owner",
      description: "Full access, including billing and ownership.",
      permissions: KEYS
    },
    "admin" => {
      name: "Admin",
      description: "Full access except billing.",
      permissions: KEYS - %w[billing.manage]
    },
    "manager" => {
      name: "Manager",
      description: "Runs day-to-day inventory: counts, purchasing, approvals and reports.",
      permissions: %w[
        items.manage locations.manage stock.adjust stock.move stock.approve_adjustments stock.view_cost
        counts.perform counts.manage counts.approve checkouts.manage jobs.manage
        purchasing.manage purchasing.approve purchasing.receive picking.perform picking.manage
        reports.view data.export data.import audit.view
      ]
    },
    "member" => {
      name: "Member",
      description: "Adds items, updates stock, counts, picks and checks items in and out.",
      permissions: %w[
        items.manage stock.adjust stock.move counts.perform checkouts.manage
        purchasing.receive picking.perform reports.view
      ]
    },
    # Frontline staff on the simple crew screens (ADR-033, ADR-034): today's
    # counts and the business type's everyday jobs. No item editing, costs or
    # reports. Named by the business type (Technician, Store staff…).
    "crew" => {
      name: "Crew",
      description: "Counts and does the everyday jobs (waste, deliveries, moves, using stock), on simple screens.",
      permissions: %w[counts.perform stock.adjust stock.move purchasing.receive picking.perform checkouts.manage],
      crew_screens: true
    },
    "viewer" => {
      name: "Viewer",
      description: "Can look but not change anything.",
      permissions: %w[reports.view]
    }
  }.freeze

  def self.valid?(permission) = ALL.key?(permission.to_s)
end
