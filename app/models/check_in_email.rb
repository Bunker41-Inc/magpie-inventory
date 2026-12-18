# One check-in email that went to someone about an organization (ADR-098): each kind goes once, and the times keep
# them a week apart.
class CheckInEmail < ApplicationRecord
  include TenantScoped

  belongs_to :user

  validates :kind, inclusion: { in: CheckIns::KINDS }
end
