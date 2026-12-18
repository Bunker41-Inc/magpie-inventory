# Emails that help a new organization get going (ADR-098): which went to whom, so each goes once and no more than one
# a week. Invitations keep their own reminder (a second link, so the first still works) and when their expiry was told.
class CreateCheckInEmails < ActiveRecord::Migration[8.1]
  def change
    create_table :check_in_emails do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.datetime :sent_at, null: false
    end
    add_index :check_in_emails, %i[organization_id user_id kind], unique: true
    add_index :check_in_emails, %i[user_id sent_at]
    add_index :check_in_emails, :sent_at

    add_column :invitations, :reminder_token_digest, :string
    add_column :invitations, :reminded_at, :datetime
    add_column :invitations, :expiry_noticed_at, :datetime
    add_index :invitations, :reminder_token_digest, unique: true, where: "reminder_token_digest IS NOT NULL"
  end
end
