# Minimal money helpers. Amounts are BigDecimal in the organization currency;
# formatting is handled with number_to_currency in views.
module Money
  CURRENCIES = {
    "USD" => "$", "CAD" => "$", "EUR" => "€", "GBP" => "£", "AUD" => "$", "NZD" => "$",
    "JPY" => "¥", "CHF" => "CHF ", "SEK" => "kr ", "NOK" => "kr ", "DKK" => "kr ", "MXN" => "$",
    "BRL" => "R$", "INR" => "₹", "ZAR" => "R", "SGD" => "$", "HKD" => "$"
  }.freeze

  # Where each of those is the money people use, to start a new organization in the right one: the device's time
  # zone says the country (America/Toronto is Canada), else its language does (en-CA).
  COUNTRIES = {
    "US" => "USD", "PR" => "USD", "GU" => "USD", "VI" => "USD", "AS" => "USD", "MP" => "USD", "UM" => "USD", "EC" => "USD",
    "SV" => "USD", "PA" => "USD", "CA" => "CAD", "GB" => "GBP", "IM" => "GBP", "JE" => "GBP", "GG" => "GBP",
    "AU" => "AUD", "NF" => "AUD", "CX" => "AUD", "CC" => "AUD", "NZ" => "NZD", "JP" => "JPY", "CH" => "CHF", "LI" => "CHF",
    "SE" => "SEK", "NO" => "NOK", "SJ" => "NOK", "DK" => "DKK", "FO" => "DKK", "GL" => "DKK", "MX" => "MXN", "BR" => "BRL",
    "IN" => "INR", "ZA" => "ZAR", "SG" => "SGD", "HK" => "HKD",
    **%w[AT BE BG HR CY EE FI FR DE GR IE IT LV LT LU MT NL PT SK SI ES AD MC SM VA ME].index_with("EUR")
  }.freeze

  # Older names some browsers still report (Chrome says Asia/Calcutta), which the zone list doesn't have.
  OLD_ZONE_NAMES = { "Asia/Calcutta" => "INR", "America/Montreal" => "CAD", "US/" => "USD", "Canada/" => "CAD", "Brazil/" => "BRL",
                     "Mexico/" => "MXN", "Australia/" => "AUD", "NZ" => "NZD", "Japan" => "JPY", "Singapore" => "SGD", "Hongkong" => "HKD",
                     "GB" => "GBP", "Eire" => "EUR" }.freeze

  module_function

  def currency_codes = CURRENCIES.keys
  def symbol(code) = CURRENCIES.fetch(code, "#{code} ")
  def format(amount, code) = ActiveSupport::NumberHelper.number_to_currency(amount, unit: symbol(code), precision: 2)

  # The currency of the country a time zone (or a language like "en-CA") is in, if it's one of CURRENCIES.
  def currency_for(zone: nil, locale: nil)
    zone = zone.to_s
    zone_currencies[zone] || zone_currencies[canonical_zone(zone)] ||
      OLD_ZONE_NAMES.find { |name, _| name.end_with?("/") ? zone.start_with?(name) : zone == name }&.last ||
      COUNTRIES[locale.to_s[/[-_]([A-Za-z]{2})\b/, 1].to_s.upcase]
  end

  # { "America/Toronto" => "CAD", … }, from the time zone database's list of countries' zones.
  def zone_currencies
    @zone_currencies ||= zone_countries.each_with_object({}) do |(country, zone), map|
      currency = COUNTRIES[country]
      map[zone] ||= currency if currency
    end.freeze
  end

  # zone.tab names one country per zone, and keeps the names devices still report (Europe/Stockholm). Without it,
  # TZInfo's own list.
  def zone_countries
    dir = TZInfo::DataSource.get.try(:zoneinfo_dir)
    tab = dir && File.join(dir, "zone.tab")
    if tab && File.exist?(tab)
      File.readlines(tab).filter_map { |line| line.split("\t").values_at(0, 2).map(&:strip) unless line.start_with?("#") || line.strip.empty? }
    else
      TZInfo::Country.all.flat_map { |country| country.zone_identifiers.map { |zone| [ country.code, zone ] } }
    end
  rescue StandardError
    []
  end

  def canonical_zone(zone)
    TZInfo::Timezone.get(zone).canonical_identifier
  rescue TZInfo::InvalidTimezoneIdentifier
    nil
  end
end
