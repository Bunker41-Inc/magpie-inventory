module Counts
  # Creates a count from a simple form: what to count (everything, locations,
  # folders, categories or chosen items), who counts, blind or not.
  class Create
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :name, :string
    attribute :scope_kind, :string, default: "everything"
    attribute :blind, :boolean, default: false
    attribute :due_on, :date
    attribute :notes, :string
    attribute :start_now, :boolean, default: true
    attribute :not_counted_days, :integer, default: 90

    attr_accessor :organization, :actor, :location_ids, :folder_ids, :category_ids, :item_ids, :assignee_ids
    attr_reader :count

    validates :scope_kind, inclusion: { in: %w[everything locations folders categories items not_counted] }
    validates :not_counted_days, numericality: { only_integer: true, in: 1..3650 }, if: -> { scope_kind == "not_counted" }
    validate :scope_selected

    def save
      return false unless valid?
      raise Authorization::NotAuthorized unless actor.can?("counts.manage")
      StockCount.transaction do
        @count = organization.stock_counts.create!(
          name: name.presence || StockCount.default_name, count_type: scope_kind == "everything" ? "full" : "partial",
          scope: scope_hash, blind:, due_on:, notes:, created_by: actor.user
        )
        assignee_users.each { |user| @count.assignments.create!(organization:, user:) }
        Start.call(count: @count, actor:) if start_now
      end
      AuditEvent.record("stock_count.created", organization:, user: actor.user, auditable: @count, data: { scope: @count.scope, blind: })
      true
    rescue ActiveRecord::RecordInvalid => e
      errors.add(:base, e.record.errors.full_messages.to_sentence)
      false
    end

    def scope_hash
      case scope_kind
      when "locations" then { "location_ids" => ids(location_ids, organization.locations) }
      when "folders" then { "folder_ids" => ids(folder_ids, organization.folders) }
      when "categories" then { "category_ids" => ids(category_ids, organization.categories) }
      when "items" then { "item_ids" => ids(item_ids, organization.items), "location_ids" => ids(location_ids, organization.locations) }.compact_blank
      when "not_counted" then { "not_counted_days" => not_counted_days }
      else {}
      end
    end

    private

    def ids(values, scope) = scope.where(id: Array(values).compact_blank).pluck(:id)

    def assignee_users
      member_ids = organization.memberships.active.where(user_id: Array(assignee_ids).compact_blank).pluck(:user_id)
      User.where(id: member_ids)
    end

    def scope_selected
      return if scope_kind == "everything"
      errors.add(:base, "Choose what to count") if scope_hash.values.all?(&:blank?)
    end
  end
end
