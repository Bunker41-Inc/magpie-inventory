# Per-organization counters (item numbers, PO-000001, SC-000001…). A single
# atomic upsert hands out values; gaps are possible on rollback, duplicates are not.
class NumberSequence < ApplicationRecord
  include TenantScoped

  def self.next!(organization, key)
    sql = sanitize_sql([ <<~SQL, organization.id, key.to_s ])
      INSERT INTO number_sequences (organization_id, key, last_value, created_at, updated_at)
      VALUES (?, ?, 1, now(), now())
      ON CONFLICT (organization_id, key)
      DO UPDATE SET last_value = number_sequences.last_value + 1, updated_at = now()
      RETURNING last_value
    SQL
    connection.select_value(sql).to_i
  end
end
