class RecentView < ApplicationRecord
  include TenantScoped

  KEEP = 20

  belongs_to :user
  belongs_to :item

  def self.track!(user:, item:)
    upsert({ organization_id: item.organization_id, user_id: user.id, item_id: item.id, viewed_at: Time.current },
           unique_by: %i[organization_id user_id item_id])
    stale = where(organization_id: item.organization_id, user_id: user.id).order(viewed_at: :desc).offset(KEEP).pluck(:id)
    where(id: stale).delete_all if stale.any?
  end
end
