# Invite links (ADR-077): a link to share for a role, instead of an address per person. It expires, has a number of
# uses and can be turned off. The token is kept as a digest to find the link by, and encrypted so the people who can
# invite can copy it again.
class CreateInviteLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :invite_links do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :role_id, null: false
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :token_digest, null: false
      t.text :token, null: false
      t.bigint :location_ids, array: true, null: false, default: []
      t.integer :max_uses, null: false
      t.integer :uses_count, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :invite_links, :token_digest, unique: true
    add_index :invite_links, [ :organization_id, :expires_at ]
    add_foreign_key :invite_links, :roles, column: [ :organization_id, :role_id ], primary_key: [ :organization_id, :id ]
    add_check_constraint :invite_links, "max_uses BETWEEN 1 AND 100", name: "invite_links_max_uses_check"
    add_check_constraint :invite_links, "uses_count >= 0 AND uses_count <= max_uses", name: "invite_links_uses_count_check"
  end
end
