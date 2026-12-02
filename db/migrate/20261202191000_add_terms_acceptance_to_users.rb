# Which version of the Terms (Legal.updated_on) each person accepted, and when: on signing up, and on accepting an
# invitation. Empty on copies without the Terms and Privacy pages (Legal.pages?), and for accounts made before this.
class AddTermsAcceptanceToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :terms_accepted_at, :datetime
    add_column :users, :terms_version, :string
  end
end
