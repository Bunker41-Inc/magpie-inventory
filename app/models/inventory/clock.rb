module Inventory
  # One clock for everything that is compared in time: ledger movements,
  # count snapshots and count entries all use the database's clock_timestamp()
  # (not transaction start time, not app-server time), read *after* row locks
  # are held, so "before/after the snapshot" is unambiguous.
  module Clock
    module_function

    def now
      ActiveRecord::Base.connection.select_value("SELECT clock_timestamp()").then do |value|
        value.is_a?(Time) ? value.in_time_zone : Time.zone.parse(value.to_s)
      end
    end
  end
end
