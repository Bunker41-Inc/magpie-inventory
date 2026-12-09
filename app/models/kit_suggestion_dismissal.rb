# "Not a kit" said to a "Make a kit?" suggestion (Kits::Suggestions, ADR-080), for the whole organization: those items
# (and any few of them) aren't offered as a kit again.
class KitSuggestionDismissal < ApplicationRecord
  include TenantScoped

  belongs_to :user, optional: true

  normalizes :item_ids, with: ->(ids) { Array(ids).map(&:to_i).uniq.sort }

  validates :item_ids, length: { minimum: 2 }
end
