module Imports
  # The words a file uses for units ("PC", "GAL", "carton", "sleeve"), matched to
  # the organization's own units, for the preview (Validate) and the import (Run).
  #
  # * The organization's unit, by name or abbreviation, singular or plural.
  # * Other ways of writing a common unit: pc, pcs and ea are Each; gal is Gallon.
  #   One the organization doesn't have yet is made with the usual name.
  # * A container (case, sleeve, box) where the file says how many are in it
  #   ("12oz hot cups (sleeve of 50)", or a Units per pack column): the item is
  #   counted one by one, with the container as a pack (ADR-026), so 14 sleeves
  #   of 50 is 700. Costs and minimums in the row are per container, so they're
  #   worked out per one too. The person can turn this off (packs_from_units).
  # * Anything else becomes a new unit, counted in whole numbers unless the file
  #   has fractions of it.
  #
  # The preview lists the new units, so nothing is made without being shown.
  class Units
    Match = Data.define(:word, :name, :abbreviation, :decimal_places, :unit_id, :pack_name, :pack_quantity) do
      def new? = unit_id.nil?
      def pack? = pack_quantity.present?
      def key = name.downcase
    end

    STANDARD = [
      { name: "Each", abbreviation: "ea", decimal_places: 0, words: %w[each ea pc pcs piece pieces unit units ct count item items u qty] },
      { name: "Pair", abbreviation: "pr", decimal_places: 0, words: %w[pair pairs pr prs] },
      { name: "Kilogram", abbreviation: "kg", decimal_places: 3, words: %w[kg kgs kilo kilos kilogram kilograms kilogramme kilogrammes] },
      { name: "Gram", abbreviation: "g", decimal_places: 0, words: %w[g gr grm gram grams gramme grammes] },
      { name: "Pound", abbreviation: "lb", decimal_places: 2, words: %w[lb lbs pound pounds] },
      { name: "Ounce", abbreviation: "oz", decimal_places: 2, words: %w[oz ozs ounce ounces] },
      { name: "Liter", abbreviation: "L", decimal_places: 2, words: %w[l lt ltr ltrs liter liters litre litres] },
      { name: "Millilitre", abbreviation: "mL", decimal_places: 0, words: %w[ml mls millilitre millilitres milliliter milliliters] },
      { name: "Gallon", abbreviation: "gal", decimal_places: 2, words: %w[gal gals gallon gallons] },
      { name: "Quart", abbreviation: "qt", decimal_places: 2, words: %w[qt qts quart quarts] },
      { name: "Meter", abbreviation: "m", decimal_places: 2, words: %w[m mtr mtrs meter meters metre metres] },
      { name: "Centimetre", abbreviation: "cm", decimal_places: 1, words: %w[cm cms centimetre centimetres centimeter centimeters] },
      { name: "Foot", abbreviation: "ft", decimal_places: 2, words: %w[ft foot feet] },
      { name: "Square metre", abbreviation: "m²", decimal_places: 2, words: %w[m2 sqm m²] },
      { name: "Square foot", abbreviation: "sq ft", decimal_places: 2, words: %w[sqft ft2 ft²] }
    ].freeze

    # What things come in. With a count, each one is a pack; without, the word is a unit of its own.
    CONTAINERS = %w[case carton box sleeve pack packet bag tray crate bundle roll tub pail bucket drum tube bottle can jar tin pouch kit dozen].freeze
    COUNT_WORDS = %w[ct count pk pcs pc pieces each ea units].freeze

    def initialize(org, packs: true)
      @org = org
      @packs = packs
      @units = org.units.to_a
    end

    # One row's unit: the word in the file, the item's name (it may say "sleeve of 50") and its Units per pack.
    def match(word, name: nil, pack_name: nil, pack_quantity: nil)
      clean = self.class.clean(word)
      return nil if clean.empty?
      if (unit = own_unit(clean)) then return from_unit(word, unit)
      end
      if (standard = standard_for(clean)) then return from_standard(word, standard)
      end
      singular = clean.singularize
      if @packs && CONTAINERS.include?(singular) && (count = count_in(singular, name:, pack_name:, pack_quantity:))
        each = standard_for("each")
        base = own_standard(each) ? from_unit(word, own_standard(each)) : from_standard(word, each)
        return base.with(pack_name: singular.capitalize, pack_quantity: count)
      end
      Match.new(word:, name: singular.capitalize.first(40), abbreviation: clean.first(10), decimal_places: 0, unit_id: nil, pack_name: nil, pack_quantity: nil)
    end

    def self.clean(word) = word.to_s.downcase.strip.delete_suffix(".").squeeze(" ")

    # "sleeve of 50", "case of 12", "50/sleeve", "12 per case", "100 ct", "6-pack", "12 x 1L".
    def self.count_in_name(container, name)
      text = name.to_s.downcase
      plural = container.pluralize
      words = Regexp.union(container, plural)
      count = text[/\b(?:#{words})\s+of\s+(\d+)\b/, 1] ||
              text[/\b(\d+)\s*(?:\/|per|a|to a|in a|in each)\s*(?:#{words})\b/, 1] ||
              text[/\b(\d+)\s*-?\s*(?:#{Regexp.union(COUNT_WORDS)})\b/, 1] ||
              text[/\b(\d+)\s*[x×]\s*\d/, 1]
      count = text[/\b(\d+)\s*-?\s*pack\b/, 1] if count.nil? && container == "pack"
      count = "12" if count.nil? && container == "dozen"
      count&.to_i
    end

    private

    def count_in(container, name:, pack_name:, pack_quantity:)
      from_column = pack_quantity.to_d if pack_quantity.present? && (pack_name.blank? || self.class.clean(pack_name).singularize == container)
      count = from_column || self.class.count_in_name(container, name)
      count if count && count > 1 && count == count.to_i
    end

    def own_unit(clean)
      singular = clean.singularize
      @units.find { |u| [ u.name, u.abbreviation ].any? { |n| [ clean, singular ].include?(self.class.clean(n)) } }
    end

    def standard_for(clean)
      STANDARD.find { |s| s[:words].include?(clean) || s[:words].include?(clean.delete(" ")) }
    end

    # The organization's unit for a common one ("Litre" or "L" for Liter), however it's spelled there.
    def own_standard(standard)
      @units.find { |u| standard[:words].include?(self.class.clean(u.name)) || standard[:words].include?(self.class.clean(u.abbreviation)) || self.class.clean(u.name) == standard[:name].downcase }
    end

    def from_standard(word, standard)
      unit = own_standard(standard)
      return from_unit(word, unit) if unit
      Match.new(word:, name: standard[:name], abbreviation: standard[:abbreviation], decimal_places: standard[:decimal_places], unit_id: nil, pack_name: nil, pack_quantity: nil)
    end

    def from_unit(word, unit)
      Match.new(word:, name: unit.name, abbreviation: unit.abbreviation, decimal_places: unit.decimal_places, unit_id: unit.id, pack_name: nil, pack_quantity: nil)
    end
  end
end
