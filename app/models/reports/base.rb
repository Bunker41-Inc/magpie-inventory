module Reports
  class Base
    FILTERS = %i[date_from date_to location_id category_id tag_id vendor_id user_id item_id kind status job_reference stock_count_id].freeze
    PREVIEW_LIMIT = 100

    class << self
      attr_reader :title, :description, :filter_fields, :group

      def report(title:, description:, filters: [], group: "Inventory")
        @title, @description, @filter_fields, @group = title, description, filters, group
      end

      def key = Reports.registry.key(self)
      def permission = "reports.view"
    end

    attr_reader :organization, :membership, :filters

    def initialize(organization:, membership:, filters: {})
      @organization, @membership = organization, membership
      @filters = filters.to_h.symbolize_keys.slice(*FILTERS).compact_blank
    end

    def title = self.class.title
    def show_cost? = membership.can?("stock.view_cost")
    def visible_columns = columns.reject { |c| c.cost && !show_cost? }

    # Array of hashes keyed by column key (formatted values are computed by exporters).
    def rows(limit: nil)
      records = limit ? query.limit(limit) : query
      records.map { |r| row(r) }
    end

    def each_row(batch_size: 1000, &block)
      query.in_batches(of: batch_size) { |batch| batch.each { |r| block.call(row(r)) } }
    end

    def count = query.count(:all).then { |c| c.is_a?(Hash) ? c.size : c }
    def summary = nil
    # Said under the filters when the report uses a period nobody picked.
    def period_note = nil

    private

    def date_range
      from = parse_date(filters[:date_from])&.beginning_of_day
      to = parse_date(filters[:date_to])&.end_of_day
      from || to ? (from..to) : nil
    end

    def parse_date(value) = value.present? ? (Date.iso8601(value.to_s) rescue nil) : nil

    def visible_location_ids
      @visible_location_ids ||= membership.visible_locations.pluck(:id)
    end

    def location_scope_ids
      ids = visible_location_ids
      return ids if filters[:location_id].blank?
      ids & Location.subtree_of(filters[:location_id].to_i).where(organization:).pluck(:id)
    end

    # The category filtered to and the ones inside it.
    def category_subtree = Category.subtree_of(filters[:category_id].to_i).where(organization:)

    def filter_items(scope)
      scope = scope.where(items: { category_id: category_subtree.select(:id) }) if filters[:category_id]
      scope = scope.where(items: { vendor_id: filters[:vendor_id] }) if filters[:vendor_id]
      scope = scope.where(items: { id: ItemTag.where(organization:, tag_id: filters[:tag_id]).select(:item_id) }) if filters[:tag_id]
      scope = scope.where(items: { id: filters[:item_id] }) if filters[:item_id]
      scope
    end
  end
end
