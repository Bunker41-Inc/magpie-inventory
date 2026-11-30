module Reports
  # Everything recorded outside the stock ledger (AuditEvent): edits to items,
  # places and settings, people and roles, approvals, orders, imports and
  # exports, with who, when and from where. Stock changes have their own
  # record in Activity. Changes made by support staff are marked as theirs.
  class AuditLog < Base
    report title: "Audit log", description: "Who changed what outside stock: items, places, settings, people, orders, approvals and exports, with when and from where.",
           filters: %i[date_from date_to user_id kind], group: "Activity"
    LINKED = %w[Item Location PurchaseOrder StockCount PickList Job AdjustmentRequest Checkout].freeze
    # Record ids and device ids mean nothing to a reader; the Record column names the record.
    HIDDEN_DETAILS = /(\A|_)(id|ids|item|location|device|token)\z/

    def self.permission = "audit.view"
    def self.kind_label = "About"
    def self.kind_blank = "Anything"

    def self.kind_options(organization = Current.organization)
      AuditEvent.where(organization:).distinct.pluck(Arel.sql("split_part(action, '.', 1)")).sort.map { |area| [ area.humanize, area ] }
    end

    def columns
      [ Column.new(key: :at, label: "When", type: :datetime), Column.new(key: :user, label: "Person"), Column.new(key: :action, label: "What"),
        Column.new(key: :record, label: "Record"), Column.new(key: :details, label: "Details"), Column.new(key: :from, label: "From") ]
    end

    def query
      scope = AuditEvent.where(organization:).preload(:user, :auditable)
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(user_id: filters[:user_id]) if filters[:user_id]
      scope = scope.where("action LIKE ?", "#{AuditEvent.sanitize_sql_like(filters[:kind].to_s)}.%") if filters[:kind]
      scope.recent
    end

    def row(event)
      support = event.data["support_session_id"].present?
      record = event.auditable
      { at: event.created_at, user: [ event.user&.name || "System", ("(support)" if support) ].compact.join(" "),
        action: event.action.tr("._", "  ").capitalize, record: record_label(event), details: details(event.data),
        from: [ event.ip_address, (UserSession.describe_device(event.user_agent) if event.user_agent.present?) ].compact.join(" · "),
        links: (LINKED.include?(event.auditable_type) && record ? { record: } : {}) }
    end

    private

    def record_label(event)
      record = event.auditable
      return "" unless event.auditable_type
      return "#{event.auditable_type.titleize} ##{event.auditable_id} (deleted)" unless record
      %i[reference path_name name title email].each { |m| (v = record.try(m)).present? && (return v.to_s) }
      "#{event.auditable_type.titleize} ##{record.id}"
    end

    def details(data)
      changes = data["changes"].is_a?(Hash) ? data["changes"].first(5).map { |attr, (from, to)| "#{attr.humanize}: #{from.presence || 'blank'} → #{to.presence || 'blank'}" } : []
      rest = data.except("changes", "support_session_id").reject { |k, v| k.match?(HIDDEN_DETAILS) || v.is_a?(Hash) }.first(4)
                 .map { |k, v| "#{k.humanize}: #{v.is_a?(Array) ? v.first(5).join(', ') : v}" }
      (changes + rest).join("; ").truncate(300)
    end
  end
end
