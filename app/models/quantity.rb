# Formatting and parsing of exact decimal quantities.
module Quantity
  module_function

  def format(value, item = nil, unit: true)
    return "—" if value.nil?
    places = item&.decimal_places || 4
    rounded = BigDecimal(value.to_s).round(places)
    text = rounded.is_a?(Integer) ? rounded.to_s : rounded.to_s("F")
    text = text.sub(/\.?0+\z/, "") if text.include?(".")
    text = ActiveSupport::NumberHelper.number_to_delimited(text)
    unit && item ? "#{text} #{item.unit_label}" : text
  end

  # Canonical string for APIs: "8", "2.5" (no float, no trailing zeros).
  def to_api(value)
    return nil if value.nil?
    text = BigDecimal(value.to_s).to_s("F")
    text.include?(".") ? text.sub(/\.?0+\z/, "") : text
  end

  # Parses user input ("1,250.5") into a BigDecimal, or nil when invalid.
  def parse(input)
    text = input.to_s.strip.delete(",").delete(" ")
    return nil unless text.match?(/\A[+-]?\d+(\.\d+)?\z/) || text.match?(/\A[+-]?\.\d+\z/)
    BigDecimal(text)
  end
end
