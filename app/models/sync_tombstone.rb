# Tells offline clients that a record was archived or deleted.
class SyncTombstone < ApplicationRecord
  include TenantScoped

  def self.record!(record)
    create!(organization_id: record.organization_id, record_type: record.class.name, record_id: record.id, created_at: Time.current)
  end
end
