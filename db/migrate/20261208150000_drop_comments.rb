# Comments and @mentions are gone (ADR-065): their table, the mention notifications already sent, and the mention
# choice in each person's notification settings. Rolling back brings the table back empty.
class DropComments < ActiveRecord::Migration[8.1]
  def up
    execute "DELETE FROM notifications WHERE kind = 'mention'"
    execute "UPDATE memberships SET notification_preferences = notification_preferences - 'mention' WHERE notification_preferences ? 'mention'"
    drop_table :comments
  end

  def down
    create_table :comments do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :commentable_type, null: false
      t.bigint :commentable_id, null: false
      t.references :user, null: false, foreign_key: true, index: false
      t.text :body, null: false
      t.bigint :mentioned_user_ids, array: true, null: false, default: []
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :comments, [ :organization_id, :commentable_type, :commentable_id, :created_at ], name: "index_comments_on_commentable"
  end
end
