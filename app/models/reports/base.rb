module Reports
  class Base
    FILTERS = %i[view date_from date_to days location_id category_id tag_id vendor_id user_id item_id kind status job_reference stock_count_id].freeze
    PREVIEW_LIMIT = 100

    class << self
      attr_reader :title, :description, :filter_fields, :group

      def report(title:, description:, filters: [], group: "Inventory")
        @title, @description, @filter_fields, @group = title, description, filters, group
      end

      # A report shown more than one way (ADR-069): { "view" => [label, "ClassName"] }, the first one the default.
      # Each view is a report class of its own (columns, query, filters); the report gives the title and the address.
      # Class names, not classes, so a view can be a subclass of its report.
      def views(list = nil)
        return @views = list.freeze if list
        @views ? @views.transform_values { |label, name| [ label, Reports.const_get(name) ] } : {}
      end

      def default_view = views.keys.first
      def title_for(view) = [ title, (views.dig(view.to_s, 0) if view.present? && view.to_s != default_view) ].compact.join(": ")

      def key = Reports.registry.key(self) || Reports.audit.key(self)
      def permission = "reports.view"

      # The report for these filters, in the view they name (or the first).
      def build(organization:, membership:, filters: {})
        filters = filters.to_h.symbolize_keys
        view = filters[:view].to_s.presence_in(views.keys) || default_view
        klass = view ? views.fetch(view).last : self
        klass.new(organization:, membership:, filters: filters.merge(view: (view unless view == default_view))).in_report(self, view)
      end
    end

    attr_reader :organization, :membership, :filters, :view

    def initialize(organization:, membership:, filters: {})
      @organization, @membership = organization, membership
      @filters = filters.to_h.symbolize_keys.slice(*FILTERS).compact_blank
    end

    # Set by .build: the report this is a view of, and which view.
    def in_report(report_class, view)
      @report_class, @view = report_class, view
      self
    end

    def report_class = @report_class || self.class
    def key = report_class.key
    def title = report_class.title_for(view)
    def description = report_class.description
    # For file names: movements-waste-2026-12-08.csv.
    def file_key = [ key, (view unless view == report_class.default_view) ].compact.join("-")
    # The filters someone set; the view is picked above them.
    def applied_filters = filters.except(:view)

    # The address of another view: the filters it has too, except the ones that mean something else there.
    def view_params(other)
      target = report_class.views.fetch(other).last
      filters.slice(*target.filter_fields).except(:kind, :status).merge(view: (other unless other == report_class.default_view)).compact
    end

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
    # What the rows count, in one line, when that isn't obvious (Low and out of stock, ADR-074).
    def explanation = nil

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
