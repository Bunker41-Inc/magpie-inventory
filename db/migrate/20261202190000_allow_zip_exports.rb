# Export everything (Reports::Archive) is a ZIP file.
class AllowZipExports < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :exports, name: "exports_format_check"
    add_check_constraint :exports, "format IN ('csv', 'xlsx', 'pdf', 'zip')", name: "exports_format_check"
  end

  def down
    execute "DELETE FROM exports WHERE format = 'zip'"
    remove_check_constraint :exports, name: "exports_format_check"
    add_check_constraint :exports, "format IN ('csv', 'xlsx', 'pdf')", name: "exports_format_check"
  end
end
