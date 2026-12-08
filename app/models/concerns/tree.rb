# Nested records (locations, categories) using a materialized ancestor array.
# Subtree queries use the GIN-indexed ancestor_ids column. Re-parenting takes a
# per-organization advisory lock so two concurrent moves can't create a cycle.
module Tree
  extend ActiveSupport::Concern

  MAX_DEPTH = 10

  included do
    belongs_to :parent, class_name: name, optional: true
    has_many :children, -> { order(:position, :name) }, class_name: name, foreign_key: :parent_id,
             inverse_of: :parent, dependent: :restrict_with_error

    scope :roots, -> { where(parent_id: nil) }

    validates_same_organization :parent
    validate :parent_must_not_create_cycle
    validate :depth_within_limit

    before_save :assign_ancestor_ids
    after_update :cascade_ancestor_ids, if: :saved_change_to_ancestor_ids?
  end

  class_methods do
    def subtree_of(node_or_id)
      id = node_or_id.is_a?(ActiveRecord::Base) ? node_or_id.id : node_or_id
      where("#{table_name}.id = :id OR :id = ANY(#{table_name}.ancestor_ids)", id: id)
    end

    # Full paths of many nodes from one query: { id => "Stores › Aisle 14 › Shelf C" }.
    # Shelves and bins repeat their names, so lists show the path.
    def path_names(nodes, separator = " › ")
      nodes = nodes.compact.uniq
      names = where(id: nodes.flat_map { |n| [ *n.ancestor_ids, n.id ] }.uniq).pluck(:id, :name).to_h
      nodes.to_h { |n| [ n.id, [ *n.ancestor_ids, n.id ].filter_map { |id| names[id] }.join(separator) ] }
    end
  end

  def ancestors
    return self.class.none if ancestor_ids.blank?
    self.class.where(id: ancestor_ids).sort_by { |a| ancestor_ids.index(a.id) }
  end

  def path
    [ *ancestors, self ]
  end

  def path_name(separator = " › ")
    path.map(&:name).join(separator)
  end

  def depth = ancestor_ids.size

  def descendant_of?(other) = ancestor_ids.include?(other.id)

  def subtree = self.class.subtree_of(self)

  # Moves this node under a new parent, holding a per-organization lock.
  def move_to!(new_parent)
    self.class.transaction do
      self.class.connection.execute(
        self.class.sanitize_sql([ "SELECT pg_advisory_xact_lock(hashtext(?), ?)", self.class.table_name, organization_id ])
      )
      reload
      new_parent&.reload
      update!(parent: new_parent)
    end
  end

  private

  def assign_ancestor_ids
    self.ancestor_ids = parent ? parent.ancestor_ids + [ parent.id ] : []
  end

  def parent_must_not_create_cycle
    return unless parent
    if persisted? && (parent.id == id || parent.ancestor_ids.include?(id))
      errors.add(:parent, "can't be inside itself")
    end
  end

  def depth_within_limit
    return unless parent
    errors.add(:parent, "is nested too deeply (max #{MAX_DEPTH} levels)") if parent.ancestor_ids.size + 1 >= MAX_DEPTH
  end

  def cascade_ancestor_ids
    old_prefix = ancestor_ids_before_last_save + [ id ]
    new_prefix = ancestor_ids + [ id ]
    self.class.where(organization_id: organization_id).where("? = ANY(ancestor_ids)", id).update_all(
      self.class.sanitize_sql([ "ancestor_ids = ARRAY[?]::bigint[] || ancestor_ids[?:]", new_prefix, old_prefix.size + 1 ])
    )
  end
end
