require "test_helper"

# Numbers in an import file (Imports::RowParser.number_text): commas between
# thousands are dropped and a decimal comma becomes a point.
class Imports::NumberTextTest < ActiveSupport::TestCase
  test "thousands, decimal commas and currency signs" do
    {
      "1,200" => "1200", "12,500.75" => "12500.75", "1,234,567" => "1234567", "$1,200.00" => "1200.00",
      "2,5" => "2.5", "1,25" => "1.25", "1.200,50" => "1200.50", "€ 3,99" => "3.99", "14" => "14", "-3" => "-3", "0.5" => "0.5"
    }.each { |raw, text| assert_equal text, Imports::RowParser.number_text(raw), raw }
    assert_equal BigDecimal("1200"), Quantity.parse(Imports::RowParser.number_text("1,200"))
  end
end
