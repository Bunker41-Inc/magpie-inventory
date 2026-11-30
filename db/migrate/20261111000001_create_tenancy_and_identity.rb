class CreateTenancyAndIdentity < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_trgm"

    create_table :organizations do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :time_zone, null: false, default: "UTC"
      t.string :currency, null: false, default: "USD", limit: 3
      t.string :use_case
      t.boolean :demo, null: false, default: false
      t.jsonb :settings, null: false, default: {}
      t.datetime :onboarded_at
      t.datetime :deletion_scheduled_at
      t.timestamps
    end
    add_index :organizations, :slug, unique: true

    create_table :users do |t|
      ## Database authenticatable
      t.string :email, null: false
      t.string :encrypted_password, null: false, default: ""
      t.string :name, null: false

      ## Recoverable
      t.string :reset_password_token
      t.datetime :reset_password_sent_at

      ## Rememberable
      t.datetime :remember_created_at

      ## Trackable
      t.integer :sign_in_count, default: 0, null: false
      t.datetime :current_sign_in_at
      t.datetime :last_sign_in_at
      t.string :current_sign_in_ip
      t.string :last_sign_in_ip

      ## Confirmable
      t.string :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      t.string :unconfirmed_email

      ## Lockable
      t.integer :failed_attempts, default: 0, null: false
      t.string :unlock_token
      t.datetime :locked_at

      ## Application
      t.string :time_zone
      t.jsonb :preferences, null: false, default: {}
      t.references :last_organization, foreign_key: { to_table: :organizations, on_delete: :nullify }
      t.boolean :staff, null: false, default: false
      t.text :otp_secret
      t.datetime :otp_enabled_at
      t.string :otp_backup_code_digests, array: true, null: false, default: []
      t.integer :otp_last_used_step
      t.datetime :deletion_requested_at

      t.timestamps null: false
    end
    add_index :users, :email, unique: true
    add_index :users, :reset_password_token, unique: true
    add_index :users, :confirmation_token, unique: true
    add_index :users, :unlock_token, unique: true

    create_table :roles do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :key, null: false
      t.string :name, null: false
      t.string :description
      t.string :permissions, array: true, null: false, default: []
      t.boolean :system, null: false, default: false
      t.timestamps
    end
    add_index :roles, [ :organization_id, :key ], unique: true
    add_index :roles, "organization_id, lower(name)", unique: true, name: "index_roles_on_org_and_lower_name"
    add_index :roles, [ :organization_id, :id ], unique: true

    create_table :memberships do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :role_id, null: false
      t.string :status, null: false, default: "active"
      t.references :invited_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.jsonb :notification_preferences, null: false, default: {}
      t.datetime :last_active_at
      t.timestamps
    end
    add_index :memberships, [ :organization_id, :user_id ], unique: true
    add_index :memberships, [ :organization_id, :id ], unique: true
    add_foreign_key :memberships, :roles, column: [ :organization_id, :role_id ], primary_key: [ :organization_id, :id ]
    add_check_constraint :memberships, "status IN ('active', 'suspended')", name: "memberships_status_check"

    create_table :invitations do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :email, null: false
      t.bigint :role_id, null: false
      t.references :invited_by, null: false, foreign_key: { to_table: :users }
      t.string :token_digest, null: false
      t.bigint :location_ids, array: true, null: false, default: []
      t.text :message
      t.datetime :expires_at, null: false
      t.datetime :accepted_at
      t.references :accepted_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :invitations, :token_digest, unique: true
    add_index :invitations, [ :organization_id, :email ]
    add_foreign_key :invitations, :roles, column: [ :organization_id, :role_id ], primary_key: [ :organization_id, :id ]

    # A server-side record for every sign-in so sessions can be listed and revoked.
    create_table :user_sessions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :token_digest, null: false
      t.string :ip_address
      t.string :user_agent
      t.string :platform
      t.datetime :last_seen_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :user_sessions, :token_digest, unique: true

    create_table :api_tokens do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :token_digest, null: false
      t.string :token_prefix, null: false
      t.string :scopes, array: true, null: false, default: []
      t.string :kind, null: false, default: "personal"
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :api_tokens, :token_digest, unique: true
    add_index :api_tokens, [ :organization_id, :user_id ]
    add_check_constraint :api_tokens, "kind IN ('personal', 'device', 'integration')", name: "api_tokens_kind_check"

    create_table :number_sequences do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :key, null: false
      t.bigint :last_value, null: false, default: 0
      t.timestamps
    end
    add_index :number_sequences, [ :organization_id, :key ], unique: true

    create_table :audit_events do |t|
      t.references :organization, foreign_key: { on_delete: :cascade }, index: false
      # Users are anonymized, never deleted, so audit attribution survives (no ON DELETE).
      t.references :user, foreign_key: true, index: false
      t.string :action, null: false
      t.string :auditable_type
      t.bigint :auditable_id
      t.jsonb :data, null: false, default: {}
      t.string :ip_address
      t.string :user_agent
      t.string :request_id
      t.datetime :created_at, null: false
    end
    add_index :audit_events, [ :organization_id, :created_at ]
    add_index :audit_events, [ :organization_id, :auditable_type, :auditable_id ], name: "index_audit_events_on_auditable"
    add_index :audit_events, [ :organization_id, :user_id, :created_at ]
  end
end
