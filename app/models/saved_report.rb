class SavedReport < ApplicationRecord
  include TenantScoped

  belongs_to :user

  validates :name, presence: true, length: { maximum: 80 }
  validates :report_key, inclusion: { in: ->(_) { Reports.keys } }

  scope :visible_to, ->(user) { where(user:).or(where(shared: true)) }
end
