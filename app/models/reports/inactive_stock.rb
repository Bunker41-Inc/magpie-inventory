module Reports
  # Usage's Inactive view (ADR-069): stock on hand with no stock change at that
  # item and place in a number of days (90 unless picked), or, with "Nothing
  # used or sold", none that used it: the dead stock Usage showed before. Fixing
  # the record (a count's adjustment, a correction) isn't moving stock, so it
  # doesn't make stock active. Most valuable first, with when it last moved or
  # was used. Built by Usage's own queries, with a different window and activity.
  class InactiveStock < Usage
    DEFAULT_DAYS = 90
    MAX_DAYS = 3650
    RECORD_FIXES = %w[count_adjustment correction].freeze

    report title: "Inactive stock", description: "Stock on hand that hasn't moved in a number of days, most valuable first.",
           filters: %i[days kind location_id] + (FILTERS & %i[folder_id category_id vendor_id tag_id]), group: "Activity"

    def self.kind_label = "Inactive means"
    def self.kind_blank = "Nothing moved"
    def self.kind_options = [ [ "Nothing used or sold (dead stock)", "unused" ] ]

    def unused? = true
    def only_usage? = filters[:kind] == "unused"

    def days
      picked = filters[:days].to_i
      picked.positive? ? [ picked, MAX_DAYS ].min : DEFAULT_DAYS
    end

    def columns
      [ Column.new(key: :item, label: "Item"), Column.new(key: :sku, label: "SKU", type: :code), Column.new(key: :location, label: "Location"),
        Column.new(key: :last_used, label: only_usage? ? "Last used" : "Last moved", type: :datetime),
        Column.new(key: :on_hand, label: "On hand", type: :quantity), Column.new(key: :value, label: "Value on hand", type: :money, cost: true) ]
    end

    def period = @period ||= (days.days.ago.beginning_of_day..Time.current)

    def period_note
      since = period.begin.to_date.strftime("%b %-d, %Y")
      "Stock on hand that hasn't #{only_usage? ? 'been used or sold' : 'moved'} in the last #{days} #{'day'.pluralize(days)} (since #{since})."
    end

    def summary = super&.transform_keys { "Value of inactive stock" }

    private

    def activity = only_usage? ? super : StockMovement.arel_table[:reason].not_in(RECORD_FIXES)
  end
end
