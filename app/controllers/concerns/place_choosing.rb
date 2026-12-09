# The place pickers on the stock screens (Locations::Choices, ADR-075): where the item is first, with how much, then
# this person's recent places, then the rest; starting on the place they'd most likely pick.
module PlaceChoosing
  extend ActiveSupport::Concern

  private

  def stock_habits = @stock_habits ||= StockHabits.new(current_membership)

  def place_choices(places, item = nil) = Locations::Choices.new(places:, habits: stock_habits, item:)
end
