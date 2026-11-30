# The same till file uploaded twice is recognized by its checksum, so the rows
# an earlier import already took off stock aren't taken off again.
class AddChecksumToSalesImports < ActiveRecord::Migration[8.1]
  def change
    add_column :sales_imports, :checksum, :string
    add_index :sales_imports, %i[organization_id checksum]
  end
end
