# How long stock lasts, in plain words (ADR-078). Every number says what it's based on.
module ForecastsHelper
  # "about 1.3 a day", "about 2 a week", "about 3 a month"; in the item's unit when it isn't "each" ("about 4 L a day").
  # A day once it reads as 1 or more (0.98 a day is "about 1 a day", not "about 6.9 a week").
  def usage_rate_words(daily_rate, item)
    rate = daily_rate.to_d
    unit = item.unit_label == "ea" ? "" : " #{item.unit_label}"
    if rate.round(1) >= 1 then "about #{rate_number(rate)}#{unit} a day"
    elsif (rate * 7).round(1) >= 1 then "about #{rate_number(rate * 7)}#{unit} a week"
    else "about #{rate_number(rate * 30)}#{unit} a month"
    end
  end

  # "Dec 21", or "Jan 4, 2028" outside this year.
  def forecast_date(day, today = current_organization.zone.today)
    day.strftime(day.year == today.year ? "%b %-d" : "%b %-d, %Y")
  end

  # "About 12 days left at this rate · runs out around Dec 21" (Inventory::Forecast::Outlook). brief: for a line that
  # already says the rate ("about 12 days left · runs out around Dec 21").
  def days_left_words(outlook, brief: false)
    days = outlook.days_left
    return unless days
    rate = brief ? "" : " at this rate"
    words = if outlook.out? then "Out of stock now"
    elsif days < 1 then "Could run out today#{rate}"
    elsif days > 365 then "More than a year's worth#{rate}"
    else "About #{pluralize(days, 'day')} left#{rate} · runs out around #{forecast_date(outlook.runs_out_on, outlook.today)}"
    end
    brief ? words.downcase_first : words
  end

  # "Dec 21" and "12 days" for the item list, or "Out now"; nil without a rate.
  def runs_out_cell(outlook)
    days = outlook&.days_left
    return unless days
    return [ "Out now", nil ] if outlook.out?
    return [ "Over a year", nil ] if days > 365
    [ forecast_date(outlook.runs_out_on, outlook.today), days < 1 ? "today" : pluralize(days, "day") ]
  end

  # What a rate is worked out from: "17 L used, 9 times, in the last 60 days; recent weeks count more."
  def usage_basis_words(rate, item)
    span = [ rate.history_days, Inventory::Forecast::WINDOW_DAYS ].min
    "#{qty(rate.used, item)} used, #{pluralize(rate.uses, 'time')}, in the last #{pluralize(span, 'day')}; recent weeks count more."
  end

  # Why there's no rate yet: too little history (Forecast::MIN_HISTORY_DAYS, MIN_USES), or nothing used lately.
  def no_rate_words(rate, item)
    need = "Magpie needs at least #{Inventory::Forecast::MIN_USES} uses over #{Inventory::Forecast::MIN_HISTORY_DAYS / 7} weeks to say how long it lasts."
    if rate && rate.uses.positive?
      "Not enough history yet: used #{rate.uses == 1 ? 'once' : rate.uses == 2 ? 'twice' : "#{rate.uses} times"} in the last #{pluralize(rate.history_days, 'day')}. #{need}"
    elsif item.created_at > Inventory::Forecast::MIN_HISTORY_DAYS.days.ago
      "Not enough history yet. #{need}"
    else
      "Not used in the last #{Inventory::Forecast::WINDOW_DAYS} days, so there's nothing to say how long it lasts."
    end
  end

  # How long more takes to arrive, and where that comes from (Purchasing::LeadTimes::Lead).
  def lead_words(lead)
    name = lead.vendor&.name
    if lead.typed? then "#{name} takes #{pluralize(lead.days, 'day')}"
    elsif lead.learned? then "#{name}'s orders usually take #{pluralize(lead.days, 'day')} (last #{pluralize(lead.orders, 'order')})"
    elsif name then "#{name} has no lead time yet, so a week is assumed"
    else "it has no vendor, so a week to restock is assumed"
    end
  end

  # "Suggested minimum 9: you use about 1.3 a day and Northern Filtration takes 5 days, plus 7 days to spare."
  def suggestion_words(suggestion)
    item = suggestion.item
    "Suggested minimum #{qty(suggestion.minimum, item)}: you use #{usage_rate_words(suggestion.daily_rate, item)}" \
      "#{" there" if suggestion.location} and #{lead_words(suggestion.lead)}, plus #{Inventory::Forecast::SAFETY_DAYS} days to spare."
  end

  # "Yours is 658, about 404 days' worth." for a minimum far from what usage says.
  def current_minimum_words(suggestion)
    return if suggestion.new?
    days = (suggestion.current_minimum / suggestion.daily_rate).round
    "Yours is #{qty(suggestion.current_minimum, suggestion.item)}, about #{days == 1 ? "a day's" : "#{number_with_delimiter(days)} days'"} worth."
  end

  # "Last December you used 3× as much: 42 L from Dec 9 to Jan 5." Only with a year of history and when the coming
  # weeks a year ago were clearly busier (UsageRate#seasonal_ratio); nil otherwise.
  def seasonal_words(rate, item, today = current_organization.zone.today)
    ratio = rate&.seasonal_ratio or return
    from = today - 365
    to = from + Inventory::Forecast::SEASON_DAYS - 1
    month = (from + Inventory::Forecast::SEASON_DAYS / 2).strftime("%B")
    span = "#{qty(rate.last_year_used, item)} from #{from.strftime('%b %-d')} to #{to.strftime('%b %-d')}"
    if ratio == :none_lately then "Last #{month} you used #{span}, though hardly any lately."
    else "Last #{month} you used #{rate_number(ratio, whole_from: 3)}× as much: #{span}."
    end
  end

  private

  def rate_number(value, whole_from: 10)
    value = value.to_d
    rounded = value.round(value >= whole_from ? 0 : 1)
    number_with_delimiter(rounded.to_s("F").sub(/\.0\z/, ""))
  end
end
