class CheckoutReturn < ApplicationRecord
  include TenantScoped

  belongs_to :checkout
  belongs_to :location
  belongs_to :returned_by, class_name: "User", optional: true
  belongs_to :stock_transaction, optional: true
end
