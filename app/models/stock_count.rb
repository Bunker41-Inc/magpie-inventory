# A physical inventory count. Lifecycle:
#
#   draft → in_progress → in_review → completed
#     ↘          ↘             ↘
#                 voided (from any non-final state)
#
# in_review can go back to in_progress when recounts are requested.
# Stock changes only when an authorized reviewer completes the count.
class StockCount < ApplicationRecord
  include TenantScoped

  STATUSES = %w[draft in_progress in_review completed voided].freeze
  TYPES = { "full" => "Full count", "partial" => "Partial count", "cycle" => "Cycle count", "recount" => "Recount" }.freeze
  TRANSITIONS = {
    "draft" => %w[in_progress voided],
    "in_progress" => %w[in_review voided],
    "in_review" => %w[in_progress completed voided],
    "completed" => [],
    "voided" => []
  }.freeze

  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :completed_by, class_name: "User", optional: true
  belongs_to :recount_of, class_name: "StockCount", optional: true
  belongs_to :count_template, optional: true
  belongs_to :completion_transaction, class_name: "StockTransaction", optional: true
  has_many :lines, class_name: "StockCountLine", dependent: :delete_all
  has_many :entries, class_name: "StockCountEntry"
  has_many :assignments, class_name: "StockCountAssignment", dependent: :delete_all
  has_many :assignees, through: :assignments, source: :user
  has_many :unknown_scans, class_name: "StockCountUnknownScan", dependent: :delete_all
  has_many :purchase_orders, dependent: :nullify # drafts made from this count

  validates :name, presence: true, length: { maximum: 120 }
  validates :status, inclusion: { in: STATUSES }
  validates :count_type, inclusion: { in: TYPES.keys }
  validate :immutable_once_final, on: :update

  before_validation :assign_number, on: :create
  # Finished, cancelled, reviewed or given a later date: its alerts clear now (ADR-079).
  after_update_commit :settle_alerts, if: -> { saved_change_to_status? || saved_change_to_due_on? }

  scope :active, -> { where(status: %w[draft in_progress in_review]) }
  scope :finished, -> { where(status: %w[completed voided]) }
  scope :recent, -> { order(created_at: :desc, id: :desc) }

  # Counts a member may open: managers and approvers see all; counters see
  # unassigned counts and the ones they're assigned to.
  def self.visible_to(membership)
    return all if membership.can?("counts.manage") || membership.can?("counts.approve")
    return none unless membership.can?("counts.perform") || membership.can?("reports.view")
    where.not(id: StockCountAssignment.select(:stock_count_id)).or(where(id: StockCountAssignment.where(user_id: membership.user_id).select(:stock_count_id)))
  end

  def self.default_name(time = Time.current) = "Count – #{time.to_date.to_fs(:long)}"

  def to_s = name
  def reference = "SC-#{number.to_s.rjust(6, '0')}"

  STATUSES.each { |s| define_method(:"#{s}?") { status == s } }

  def final? = completed? || voided?
  def counting? = in_progress?
  def can_transition_to?(target) = TRANSITIONS.fetch(status).include?(target.to_s)
  def type_label = TYPES[count_type]

  def status_label
    { "draft" => "Draft", "in_progress" => "Counting", "in_review" => "In review", "completed" => "Completed", "voided" => "Voided" }[status]
  end

  def progress_percent = lines_count.zero? ? 0 : (counted_lines_count * 100.0 / lines_count).round

  def assigned_to?(user) = assignments.exists?(user_id: user.id)

  # Anyone with counts.manage, or anyone assigned (or everyone when unassigned) with counts.perform.
  def counter?(membership)
    return false unless membership && membership.organization_id == organization_id
    return true if membership.can?("counts.manage")
    membership.can?("counts.perform") && (assignments.none? || assigned_to?(membership.user))
  end

  # Moves to a new status, enforcing the lifecycle.
  def transition_to!(target, **attrs)
    raise Counts::InvalidTransition, "A #{status_label.downcase} count can't become #{target.to_s.humanize.downcase}" unless can_transition_to?(target)
    update!(attrs.merge(status: target.to_s))
  end

  def scope_location_ids = Array(scope["location_ids"]).map(&:to_i)
  def scope_category_ids = Array(scope["category_ids"]).map(&:to_i)
  def scope_item_ids = Array(scope["item_ids"]).map(&:to_i)
  def scope_not_counted_days = scope["not_counted_days"].presence&.to_i

  def scope_description
    parts = []
    # One or two places by their path ("Aisle 14 › Shelf C"; shelf names repeat); more as a number.
    if scope_location_ids.any?
      locations = organization.locations.where(id: scope_location_ids).to_a
      parts << (locations.size <= 2 ? Location.path_names(locations).values.to_sentence : "#{locations.size} locations")
    end
    parts << "categories: #{organization.categories.where(id: scope_category_ids).map(&:name).to_sentence}" if scope_category_ids.any?
    parts << "#{scope_item_ids.size} selected items" if scope_item_ids.any?
    parts << "not counted in #{scope_not_counted_days} days" if scope_not_counted_days
    parts.empty? ? "Everything" : parts.join(" · ")
  end

  # Stock not counted in the last `days` days (never-counted stock included):
  # what a "not counted recently" count would list.
  def self.stale_levels(organization, days, membership: nil)
    levels = StockLevel.where(organization_id: organization.id).where.not(quantity: 0)
                       .joins(:item, :location).where(items: { archived_at: nil }, locations: { archived_at: nil })
                       .where("stock_levels.last_counted_at IS NULL OR stock_levels.last_counted_at < ?", days.days.ago)
    membership&.restricted_to_locations? ? levels.where(location_id: membership.visible_locations.select(:id)) : levels
  end

  # Share of counted lines whose records were right (Counts::Results), or nil
  # before completion.
  def accuracy_percent
    return nil unless completed? && matched_lines_count && counted_lines_count.positive?
    (matched_lines_count * 100.0 / counted_lines_count).round(1)
  end

  # Where people can count: locations that already have lines plus every
  # location in the count's scope (all locations for an unrestricted count),
  # so a count started before the catalog exists still has places to count.
  def countable_locations(membership)
    scoped = Counts::Scope.new(self).location_ids
    in_scope = scoped.any? ? organization.locations.where(id: scoped) : organization.locations.where(archived_at: nil)
    visible = membership.visible_locations
    visible.where(id: lines.select(:location_id)).or(visible.where(id: in_scope.select(:id))).to_a.sort_by(&:path_name)
  end

  # Book quantity when the count started: the current level minus everything
  # that moved since the snapshot.
  def book_quantity_at_snapshot(item:, location:, lot: nil)
    current = StockLevel.where(organization_id:, item:, location:, lot:).sum(:quantity)
    since = StockMovement.where(organization_id:, item:, location:, lot:).where("created_at > ?", snapshot_at).sum(:quantity_delta)
    current - since
  end

  def refresh_progress!
    counts = lines.group(:status).count
    update_columns(lines_count: counts.values.sum, counted_lines_count: counts.fetch("counted", 0), updated_at: Time.current)
  end

  private

  def assign_number
    self.number ||= organization&.next_number("stock_count")
  end

  def settle_alerts
    if final?
      Alerts::Evaluator.resolve!(organization, "count:#{id}:overdue", "finished")
      Alerts::Evaluator.resolve!(organization, "count_review:#{id}", completed? ? "reviewed" : "finished")
    elsif due_on.nil? || due_on >= organization.zone.today
      Alerts::Evaluator.resolve!(organization, "count:#{id}:overdue", "rescheduled")
    end
    # Sent back for recounts: it isn't waiting for review any more, until counting finishes again.
    Alerts::Evaluator.resolve!(organization, "count_review:#{id}", "cleared") if in_progress? && status_previously_was == "in_review"
  end

  # Completed and voided counts are immutable (only progress caches may move,
  # and those are written with update_columns).
  def immutable_once_final
    return unless status_was.in?(%w[completed voided])
    errors.add(:base, "A #{status_was} count can't be changed")
  end
end
