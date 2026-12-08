module Imports
  module Sales
    # A checked sales import's lines (ADR-034, ADR-068): its matched rows added up per item and place. Apply takes each
    # line off stock as one change and keeps what happened on the line's rows: applied, pending (waiting for
    # approval), earlier (an earlier import of the same file took it off) or why it couldn't be.
    class Lines
      include Enumerable

      # Results that mean a line is done: taken off, waiting for approval, or taken off by an earlier upload of the
      # same file.
      DONE = %w[applied pending earlier].freeze

      Line = Data.define(:item_id, :location_id, :quantity, :row_ids, :result) do
        def key = "#{item_id}:#{location_id}"
        def done? = result.in?(DONE)
      end

      def initialize(import)
        @import = import
      end

      def each(&) = lines.each(&)
      def failed = lines.reject(&:done?)

      # The earlier import that already took this line off stock, when the same file (by checksum) was uploaded and
      # taken off stock before. Uploading a file again after fixing unmatched rows then only takes off what wasn't
      # taken off yet.
      def taken_by(line) = already_taken[line.key]

      def already_taken
        @already_taken ||= if @import.checksum.blank? then {}
        else
          earlier = @import.organization.imports.sales.where(checksum: @import.checksum).where.not(id: @import.id)
          rows = ImportRow.joins(:import).merge(earlier).where(status: "imported", action: %w[applied pending])
                          .order("imports.started_at", "imports.id").pluck(:import_id, :item_id, Arel.sql("import_rows.parsed->>'location_id'"))
          imports = earlier.where(id: rows.map(&:first).uniq).index_by(&:id)
          rows.each_with_object({}) { |(import_id, item_id, location_id), taken| taken["#{item_id}:#{location_id}"] ||= imports[import_id] }
        end
      end

      private

      # In the order the file first names each item and place.
      def lines
        @lines ||= @import.rows.where(status: %w[valid imported failed skipped]).where.not(item_id: nil)
                          .pluck(:id, :item_id, Arel.sql("parsed->>'location_id'"), Arel.sql("parsed->>'quantity'"), :status, :action, :row_errors)
                          .group_by { |_, item_id, location_id| [ item_id, location_id.to_i ] }
                          .map do |(item_id, location_id), rows|
                            Line.new(item_id:, location_id:, quantity: rows.sum { |row| BigDecimal(row[3]) }, row_ids: rows.map(&:first), result: result(*rows.first[4..]))
                          end
      end

      def result(status, action, errors)
        case status
        when "imported" then action
        when "skipped" then "earlier"
        when "failed" then errors.first
        end
      end
    end
  end
end
