class ImportRow < ApplicationRecord
  include TenantScoped

  belongs_to :import
  belongs_to :item, optional: true
end
