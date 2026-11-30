module Counts
  # Translates a count's scope into SQL conditions on stock_levels (l) / items (i).
  class Scope
    def initialize(count)
      @count = count
      @org = count.organization
    end

    def conditions
      sql = [ "l.organization_id = :org", "i.archived_at IS NULL", "loc.archived_at IS NULL" ]
      binds = { org: @org.id }
      if (ids = location_ids).any?
        sql << "l.location_id IN (:location_ids)"
        binds[:location_ids] = ids
      end
      if (ids = folder_ids).any?
        sql << "i.folder_id IN (:folder_ids)"
        binds[:folder_ids] = ids
      end
      if @count.scope_category_ids.any?
        sql << "i.category_id IN (:category_ids)"
        binds[:category_ids] = @count.scope_category_ids
      end
      if @count.scope_item_ids.any?
        sql << "i.id IN (:item_ids)"
        binds[:item_ids] = @count.scope_item_ids
      end
      if (days = @count.scope_not_counted_days)
        sql << "(l.last_counted_at IS NULL OR l.last_counted_at < :not_counted_since)"
        binds[:not_counted_since] = days.days.ago
      end
      [ sql.join(" AND "), binds ]
    end

    # Location subtree ids (empty = everywhere).
    def location_ids
      return [] if @count.scope_location_ids.empty?
      @location_ids ||= @org.locations.where("id IN (:ids) OR ancestor_ids && ARRAY[:ids]::bigint[]", ids: @count.scope_location_ids).pluck(:id)
    end

    def folder_ids
      return [] if @count.scope_folder_ids.empty?
      @folder_ids ||= @org.folders.where("id IN (:ids) OR ancestor_ids && ARRAY[:ids]::bigint[]", ids: @count.scope_folder_ids).pluck(:id)
    end

    def includes?(item, location)
      return false if item.archived? || location.archived?
      return false if location_ids.any? && !location_ids.include?(location.id)
      return false if folder_ids.any? && !folder_ids.include?(item.folder_id)
      return false if @count.scope_category_ids.any? && !@count.scope_category_ids.include?(item.category_id)
      return false if @count.scope_item_ids.any? && !@count.scope_item_ids.include?(item.id)
      true
    end
  end
end
