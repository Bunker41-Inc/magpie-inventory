require "did_you_mean"

module Items
  # The words a business's items use (names, part numbers, custom fields, descriptions and notes), so a misspelt word
  # in a search can be corrected to one of them (Items::Search, ADR-073): "filtr" and "fliter" to filter, "hydrolic"
  # to hydraulic. Only words of letters: codes and numbers are never changed. Ruby's own spell checker (Jaro-Winkler,
  # then Levenshtein) picks the nearest; nothing leaves Magpie. Kept in the cache for an hour, or until items are
  # added or archived.
  class Vocabulary
    def self.for(organization_id) = new(organization_id ? words(organization_id) : [])

    def self.words(organization_id)
      items = Item.where(organization_id:).active
      Rails.cache.fetch([ "item-vocabulary", organization_id, items.count, items.maximum(:created_at)&.to_f ], expires_in: 1.hour) do
        Item.connection.select_values(Item.sanitize_sql_array([ <<~SQL.squish, items.select(:search_vector).to_sql ])).sort
          SELECT word FROM ts_stat(?) WHERE length(word) BETWEEN 3 AND 40 AND word ~ '^[[:alpha:]]+$'
        SQL
      end
    end

    def initialize(words)
      @words = words
    end

    # The words with each misspelt one corrected, as one query ("oil filter"); nil when none needed it. A word is kept
    # when it starts a word the items use, has a digit, or is under 3 letters.
    def correct(words)
      changed = false
      fixed = words.map do |word|
        next word if word.length < 3 || word.match?(/\d/) || starts_a_word?(word)
        nearest = spell_checker.correct(word).first
        changed ||= nearest.present?
        nearest || word
      end
      fixed.join(" ") if changed
    end

    private

    def starts_a_word?(word)
      index = @words.bsearch_index { |known| known >= word }
      index && @words[index].start_with?(word)
    end

    def spell_checker = @spell_checker ||= DidYouMean::SpellChecker.new(dictionary: @words)
  end
end
