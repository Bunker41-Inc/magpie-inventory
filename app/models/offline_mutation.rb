class OfflineMutation < ApplicationRecord
  include TenantScoped

  belongs_to :user
  belongs_to :api_token, optional: true
end
