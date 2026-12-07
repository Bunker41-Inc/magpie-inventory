module KitsHelper
  KIT_EXAMPLES = {
    "service" => [ "e.g. Full colour, Blow-dry", "like a full colour or a blow-dry" ],
    "job" => [ "e.g. Brake job (front), 500-hour service", "like a front brake job or a 500-hour service" ],
    "general" => [ "e.g. New starter pack, Room turnover", "like a new starter pack or a room turnover" ]
  }.freeze

  # Examples in the business's own words: a salon's kits aren't a parts room's (ADR-062).
  def kit_name_example = KIT_EXAMPLES.fetch(current_organization.preset.use, KIT_EXAMPLES["general"]).first
  def kit_examples_phrase = KIT_EXAMPLES.fetch(current_organization.preset.use, KIT_EXAMPLES["general"]).last
end
