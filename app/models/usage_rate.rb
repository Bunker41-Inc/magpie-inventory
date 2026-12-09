# How fast an item is used (ADR-078): for the whole item (location_id nil), or at a place with its own minimum (stock in
# places inside it counts, as for the minimum). Worked out from the ledger by Inventory::Forecast.refresh!, which is the
# only writer; read it through Inventory::Forecast, or directly for a page of items. Public to the rest of the app:
# anything that wants "how much of this do they get through" (search ranking, check-out suggestions) can read
# `daily_rate`, nil while there isn't enough history to say.
class UsageRate < ApplicationRecord
  include TenantScoped

  belongs_to :item
  belongs_to :location, optional: true

  scope :whole_item, -> { where(location_id: nil) }
  scope :known, -> { where("usage_rates.daily_rate > 0") }

  # Enough history to say how fast it goes: at least Forecast::MIN_HISTORY_DAYS of it and Forecast::MIN_USES uses.
  def known? = daily_rate.present? && daily_rate.positive?

  # How many days `on_hand` lasts at this rate (0 when there's none), nil without a rate.
  def days_left(on_hand)
    return unless known?
    on_hand.to_d <= 0 ? 0 : (on_hand.to_d / daily_rate).floor
  end

  # The day it runs out, at this rate, counted from `today`.
  def runs_out_on(on_hand, today)
    days = days_left(on_hand)
    days && today + days
  end

  # What was used in the same weeks a year ago, as a daily rate; nil without a year of history or enough uses then.
  def last_year_rate
    return unless last_year_used && last_year_uses.to_i >= Inventory::Forecast::MIN_USES && last_year_used.positive?
    last_year_used / Inventory::Forecast::SEASON_DAYS
  end

  # How many times the recent rate the coming weeks took last year, when that's clearly more (Forecast::SEASON_RATIO);
  # nil otherwise. An item hardly used lately but busy this time last year gives :none_lately.
  def seasonal_ratio
    last = last_year_rate or return
    return :none_lately unless known?
    ratio = last / daily_rate
    ratio >= Inventory::Forecast::SEASON_RATIO ? ratio : nil
  end
end
