# Minimal money helpers. Amounts are BigDecimal in the organization currency;
# formatting is handled with number_to_currency in views.
module Money
  CURRENCIES = {
    "USD" => "$", "CAD" => "$", "EUR" => "€", "GBP" => "£", "AUD" => "$", "NZD" => "$",
    "JPY" => "¥", "CHF" => "CHF ", "SEK" => "kr ", "NOK" => "kr ", "DKK" => "kr ", "MXN" => "$",
    "BRL" => "R$", "INR" => "₹", "ZAR" => "R", "SGD" => "$", "HKD" => "$"
  }.freeze

  module_function

  def currency_codes = CURRENCIES.keys
  def symbol(code) = CURRENCIES.fetch(code, "#{code} ")
end
