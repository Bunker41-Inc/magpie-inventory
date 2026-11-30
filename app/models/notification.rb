class Notification < ApplicationRecord
  include TenantScoped

  belongs_to :user
  belongs_to :alert, optional: true

  scope :unread, -> { where(read_at: nil) }
  scope :recent, -> { order(created_at: :desc) }

  def read? = read_at.present?
end
