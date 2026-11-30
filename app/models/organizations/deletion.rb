module Organizations
  # Organizations are deleted only after a grace period, and only by an owner
  # who confirmed by typing the name. Owners are emailed with a link to
  # export everything first.
  module Deletion
    GRACE_PERIOD = 14.days

    module_function

    def purge_due!
      Organization.where(deletion_scheduled_at: ..Time.current).find_each do |org|
        AuditEvent.create!(organization: nil, action: "organization.purged", data: { organization_id: org.id, name: org.name }, created_at: Time.current)
        org.purge!
      end
    end
  end
end
