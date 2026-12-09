require "test_helper"

# A long name on a one-line button keeps its end, where similar parts differ, as the counter's middleTrim does
# (count_session_controller.js, ADR-073).
class MiddleTrimTest < ActionView::TestCase
  include ApplicationHelper

  test "a short name is left alone" do
    assert_equal "Gloves", middle_trim("Gloves")
  end

  test "a long name keeps its bracketed part number whole" do
    trimmed = middle_trim("Hydraulic hose assembly, 1/2 in x 36 in, JIC female swivel (HY-1234-36)")
    assert_equal "Hydraulic hose assembly, 1… (HY-1234-36)", trimmed
    assert_operator trimmed.length, :<=, 40
  end

  test "otherwise its start and its end stay" do
    trimmed = middle_trim("Hydraulic hose assembly 1/2 in x 36 in female swivel both ends 48 in")
    assert_equal "Hydraulic hose assem…vel both ends 48 in", trimmed
    assert_operator trimmed.length, :<=, 40
  end
end
