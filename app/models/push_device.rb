class PushDevice < ApplicationRecord
  include TenantScoped

  belongs_to :user
  validates :platform, inclusion: { in: %w[ios android] }
  validates :token, presence: true, uniqueness: true
end
