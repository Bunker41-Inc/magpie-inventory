# Every tenant-owned model includes this. It requires an organization and gives
# a declarative way to validate that associated records belong to the same
# organization (defense in depth on top of composite foreign keys).
module TenantScoped
  extend ActiveSupport::Concern

  included do
    belongs_to :organization
    validates :organization, presence: true
  end

  class_methods do
    # validates_same_organization :folder, :category
    def validates_same_organization(*associations)
      associations.each do |association|
        validate do
          record = public_send(association)
          if record && record.organization_id != organization_id
            errors.add(association, "must belong to the same organization")
          end
        end
      end
    end
  end
end
