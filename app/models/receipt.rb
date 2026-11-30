class Receipt < ApplicationRecord
  include TenantScoped

  belongs_to :purchase_order
  belongs_to :location
  belongs_to :received_by, class_name: "User", optional: true
  belongs_to :stock_transaction, optional: true
  has_many :lines, class_name: "ReceiptLine", dependent: :destroy
end
