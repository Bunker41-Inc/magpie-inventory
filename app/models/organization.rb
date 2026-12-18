class Organization < ApplicationRecord
  include Entitlements
  # Business types and what each starts with: Organizations::Presets (ADR-034).
  USE_CASES = Organizations::Presets::ALL.transform_values(&:label).freeze

  # Optional modules. Complexity scales with need: each use case turns on a
  # sensible set, and owners can toggle them in Settings. Core features
  # (items, locations, stock, counts, labels, reports) are always on.
  FEATURES = {
    "checkouts" => { label: "Check-in & check-out", description: "Lend tools and equipment to people, with due dates." },
    "purchasing" => { label: "Purchase orders", description: "Order from vendors, approve, and receive stock." },
    "lots" => { label: "Lots & expiry dates", description: "Track batches and get warned before stock expires." },
    "serials" => { label: "Serial numbers", description: "Track individual units of tools and equipment." }
  }.freeze

  # New organizations start counting-first: only the modules that change how
  # counting works (lots, serial numbers), plus check-outs where the
  # frontline's daily work runs through them (trades, construction; ADR-034).
  # The rest are one switch away in Settings › Features.
  STARTER_FEATURES = Organizations::Presets::ALL.transform_values(&:starter_features).freeze

  # Frontline staff (cafés, stores, warehouses, technicians…) are invited to
  # the built-in Crew role (simple screens, ADR-033) unless the inviter picks another.
  CREW_USE_CASES = Organizations::Presets::ALL.values.select(&:invite_crew).map(&:key).freeze

  # Organizations created before counting-first setup never stored their
  # features; they keep these use-case defaults.
  FEATURE_DEFAULTS = Organizations::Presets::ALL.transform_values(&:legacy_features).freeze

  # Typed settings stored in the settings jsonb column. Defaults are deliberately
  # conservative (no negative stock, no self-approval).
  SETTINGS = {
    allow_negative_stock: [ :boolean, false ],
    require_adjustment_approval: [ :boolean, false ],
    adjustment_approval_threshold: [ :decimal, nil ],
    # In money (quantity × the item's cost), as well as or instead of units (ADR-079).
    adjustment_approval_value_threshold: [ :decimal, nil ],
    po_approval_required: [ :boolean, false ],
    po_approval_threshold: [ :decimal, nil ],
    allow_self_approval: [ :boolean, false ],
    allow_over_receipt: [ :boolean, false ],
    count_variance_tolerance: [ :decimal, 0 ],
    expiry_warning_days: [ :integer, 30 ],
    checkout_default_days: [ :integer, 7 ],
    digest_hour: [ :integer, 8 ],
    # Alert summaries held overnight (ADR-079): off, so a site that works nights hears at once.
    alert_quiet_hours: [ :boolean, false ],
    alert_quiet_from: [ :integer, 21 ],
    alert_quiet_until: [ :integer, 7 ]
  }.freeze

  store_accessor :settings, *SETTINGS.keys
  SETTINGS.each do |key, (type, default)|
    define_method(key) do
      raw = super()
      raw.nil? || raw == "" ? default : ActiveRecord::Type.lookup(type).cast(raw)
    end

    define_method(:"#{key}=") do |value|
      cast = value.nil? || value == "" ? nil : ActiveRecord::Type.lookup(type).cast(value)
      cast = cast.to_s if cast.is_a?(BigDecimal) # JSON-safe exact decimal
      super(cast)
    end
  end

  belongs_to :deletion_requested_by, class_name: "User", optional: true
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :roles, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :check_in_emails, dependent: :delete_all
  has_many :invite_links, dependent: :delete_all
  has_many :api_tokens, dependent: :destroy
  has_many :reorder_levels, dependent: :delete_all # before locations and items: levels reference both
  has_many :locations, dependent: :destroy
  has_many :categories, dependent: :destroy
  has_many :support_grants, dependent: :delete_all
  has_many :support_sessions, dependent: :delete_all
  has_many :units, dependent: :destroy
  has_many :vendors, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_many :custom_field_definitions, dependent: :destroy
  has_many :adjustment_requests, dependent: :delete_all # before items: requests reference them
  has_many :kits, dependent: :destroy # before items: kit lines reference them
  has_many :kit_suggestion_dismissals, dependent: :delete_all
  has_many :items, dependent: :destroy
  has_many :item_groups, dependent: :delete_all # after items, which reference them
  has_many :favorites, dependent: :delete_all
  has_many :recent_views, dependent: :delete_all
  has_many :item_barcodes
  has_many :item_units
  has_many :lots
  has_many :stock_levels
  has_many :stock_movements
  has_many :stock_transactions
  has_many :audit_events
  has_many :stock_counts, dependent: :destroy
  has_many :sync_tombstones
  has_many :people, dependent: :destroy
  has_many :checkouts, dependent: :destroy
  has_many :purchase_orders, dependent: :destroy
  has_many :receipts, dependent: :destroy
  has_many :alerts, dependent: :destroy
  has_many :saved_reports, dependent: :destroy
  has_many :exports, dependent: :destroy
  has_many :imports, dependent: :destroy
  has_many :webhook_endpoints, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_many :offline_mutations
  has_many :count_templates, dependent: :destroy

  # Shown in the organization switcher and on its PDFs. Served only to members
  # (AttachmentsController).
  has_one_attached :logo do |logo|
    logo.variant :icon, resize_to_limit: [ 128, 128 ], format: :webp, preprocessed: false
    logo.variant :print, resize_to_limit: [ 600, 600 ], format: :png, preprocessed: false # Prawn reads PNG and JPEG only
  end

  validates :name, presence: true, length: { maximum: 100 }
  validates :slug, presence: true, uniqueness: true, length: { maximum: 60 },
                   format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }, exclusion: { in: %w[new admin api app www help] }
  validates :currency, inclusion: { in: ->(_) { Money.currency_codes } }
  # Any IANA zone the browser reports (e.g. America/Toronto), not just Rails' curated list.
  validate { errors.add(:time_zone, "isn't a known time zone") if ActiveSupport::TimeZone[time_zone.to_s].nil? }
  validates :use_case, inclusion: { in: USE_CASES.keys }, allow_nil: true
  validates :alert_quiet_from, :alert_quiet_until, inclusion: { in: 0..23, message: "must be an hour of the day" }
  validates :logo, image: true

  before_validation :assign_slug, on: :create
  before_create { self.beta_joined_at ||= Time.current if Beta.enabled? }
  after_create :create_system_roles

  def to_param = slug

  # The place to suggest when nothing else says where: the first top-level place set up
  # (the shop, the warehouse), not whichever bin sorts first ("Warehouse › Cage").
  def main_location(scope = locations)
    scope.active.where(parent_id: nil).order(:created_at, :id).first || scope.active.ordered.first
  end

  def features
    settings.key?("features") ? Array(settings["features"]) : FEATURE_DEFAULTS.fetch(use_case.to_s, [])
  end

  def features=(list)
    self.settings = settings.merge("features" => Array(list).map(&:to_s) & FEATURES.keys)
  end

  def feature?(key) = features.include?(key.to_s) && plan.feature_allowed?(key)

  def role_for(key) = roles.find_by!(key: key.to_s)

  def preset = Organizations::Presets.fetch(use_case)
  def crew_use_case? = CREW_USE_CASES.include?(use_case)

  # Tools for businesses that sell over a counter (ADR-062): sales imports (ADR-068), and sizes and colours. Offered
  # where the business type does that (or hasn't been chosen), or once they've been used; a parts room never sees them.
  SELLING_USE_CASES = %w[small_business retail apparel cafe food_service salon_spa general].freeze
  VARIANT_USE_CASES = %w[small_business retail apparel general].freeze
  def sells_over_a_counter? = use_case.nil? || SELLING_USE_CASES.include?(use_case) || imports.sales.exists?
  def uses_sizes_and_colours? = use_case.nil? || VARIANT_USE_CASES.include?(use_case) || item_groups.exists?
  # Why stock gets written off here: waste for food, damage and loss for shops (ADR-034).
  def write_off_reasons = preset.write_off_profile[:reasons]
  # Where staff use stock on a job (trades, construction, auto repair, facilities), or anywhere that already
  # records them, using stock asks for an optional job reference: a work order or RO number (ADR-064).
  def job_references? = preset.use == "job" || job_references_recorded?

  def job_references_recorded?
    return @job_references_recorded if defined?(@job_references_recorded)
    @job_references_recorded = stock_transactions.where.not(job_reference: nil).exists?
  end
  def default_invite_role = roles.find_by(key: crew_use_case? ? "crew" : "member") || role_for(:member)

  # Anyone here on the crew screens? Then counts default to blind: crew count
  # what's there without seeing what's expected.
  def crew_in_use? = memberships.active.joins(:role).where(roles: { crew_screens: true }).exists?

  def owners
    users.joins(memberships: :role).where(roles: { key: "owner" }, memberships: { organization_id: id, status: "active" }).distinct
  end

  def next_number(key) = NumberSequence.next!(self, key)

  def zone = ActiveSupport::TimeZone[time_zone] || Time.zone

  # Permanently deletes the organization and everything it owns. Ledger and
  # audit rows are append-only, so the purge flag is set for this transaction
  # only. Callers (Organizations::Deletion) must have exported/confirmed first.
  def purge!
    # Item photos and attachments, the logo, and the files of exports and imports: attachments aren't foreign keys,
    # so deleting the organization's rows wouldn't remove them.
    attachment_blob_ids = ActiveStorage::Attachment.where(record_type: "Item", record_id: items.select(:id))
                                                   .or(ActiveStorage::Attachment.where(record_type: "Export", record_id: exports.select(:id)))
                                                   .or(ActiveStorage::Attachment.where(record_type: "Import", record_id: imports.select(:id)))
                                                   .or(ActiveStorage::Attachment.where(record: self)).pluck(:blob_id)
    self.class.transaction do
      self.class.connection.execute("SET LOCAL magpie.purging = 'on'")
      ActiveStorage::Attachment.where(blob_id: attachment_blob_ids).delete_all
      self.class.where(id: id).delete_all
    end
    ActiveStorage::Blob.where(id: attachment_blob_ids).find_each(&:purge_later)
  end

  private

  def assign_slug
    return if slug.present? || name.blank?
    # parameterize keeps underscores, which slugs don't allow ("My_Shop" failed setup).
    base = name.parameterize.tr("_", "-").squeeze("-").first(40).delete_suffix("-").presence || "org"
    candidate = base
    candidate = "#{base}-#{SecureRandom.alphanumeric(4).downcase}" while Organization.exists?(slug: candidate) || candidate.in?(%w[new admin api app www help])
    self.slug = candidate
  end

  def create_system_roles
    Permissions::SYSTEM_ROLES.each do |key, attrs|
      # The frontline role goes by this business's word for it: Technician, Store staff, Floor staff…
      name = key == "crew" ? preset.crew_name : attrs[:name]
      roles.create!(key:, name:, description: attrs[:description], permissions: attrs[:permissions], system: true,
                    crew_screens: attrs.fetch(:crew_screens, false))
    end
  end
end
