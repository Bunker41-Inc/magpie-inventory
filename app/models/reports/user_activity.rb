module Reports
  class UserActivity < Base
    report title: "User activity", description: "What each person did: stock changes, counting and edits.", filters: %i[date_from date_to user_id], group: "Activity"

    def self.permission = "audit.view"

    def columns
      [ Column.new(key: :user, label: "Person"), Column.new(key: :transactions, label: "Stock changes", type: :integer),
        Column.new(key: :count_entries, label: "Count entries", type: :integer), Column.new(key: :edits, label: "Other actions", type: :integer),
        Column.new(key: :last_active, label: "Last active", type: :datetime) ]
    end

    def query
      users = organization.users.order(:name)
      users = users.where(id: filters[:user_id]) if filters[:user_id]
      users
    end

    def row(user)
      range = date_range
      txns = StockTransaction.where(organization:, user:)
      entries = StockCountEntry.where(organization:, user:)
      edits = AuditEvent.where(organization:, user:)
      txns, entries, edits = [ txns.where(occurred_at: range), entries.where(created_at: range), edits.where(created_at: range) ] if range
      # Last active: whichever is latest, signing in or doing something.
      last = [ user.memberships.find_by(organization:)&.last_active_at, txns.maximum(:occurred_at), entries.maximum(:created_at) ].compact.max
      { user: user.name, transactions: txns.count, count_entries: entries.count, edits: edits.count, last_active: last }
    end
  end
end
