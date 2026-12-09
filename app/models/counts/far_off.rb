module Counts
  # A count far from what was expected: 17 where 2 were. The counting screen asks about a number like that as it's
  # typed ("That's a lot more than the 2 expected — right?") and never refuses it; on a blind count it can't ask
  # without giving the expected number away, so the review flags the line instead. count_session_controller.js
  # (farOffNote) uses the same rule.
  module FarOff
    GAP = 5
    RATIO = 3

    module_function

    # :more, :fewer or nil.
    def call(counted, expected)
      return nil if counted.nil? || expected.nil? || (counted - expected).abs < GAP
      return :more if counted >= expected * RATIO
      :fewer if counted * RATIO <= expected
    end
  end
end
