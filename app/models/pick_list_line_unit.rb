# A serial unit picked on a pick list line. Stock moves only when the list is
# completed; until then the unit stays where it is (ADR-030).
class PickListLineUnit < ApplicationRecord
  include TenantScoped

  belongs_to :pick_list_line
  belongs_to :item_unit

  validates_same_organization :pick_list_line, :item_unit
  validates :item_unit_id, uniqueness: { scope: :pick_list_line_id }

  before_validation { self.organization ||= pick_list_line&.organization }
end
