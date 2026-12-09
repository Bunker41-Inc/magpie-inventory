module Items
  # What someone typed into a search box, and the items they most likely mean (ADR-073). Only Magpie's own data.
  #
  # Exact matches (Item.search): every word typed starts a word of the item's name, SKU, vendor's part number, other
  # part numbers, custom field text, description or notes ("oil filt" finds "Oil filter"; "lf11355" and "LF-11355"
  # find each other); or the text as typed is part of the name, SKU or one of those numbers ("1355" finds LF-11355);
  # or it's a barcode, label code or serial number, matched exactly after the scanner's normalizing.
  #
  # When nothing matches, a misspelt word is corrected to the nearest word in the business's own items
  # (Items::Vocabulary), and the corrected words are searched: "oil filtr" shows the oil filters, saying so. When even
  # that finds nothing, #suggestions are the items whose names are nearest what was typed (pg_trgm), for "Did you mean".
  #
  # Given the person searching (`membership:`), #ranked puts the items they changed stock of lately first among equally
  # good matches (StockHabits#recent_items, ADR-080).
  class Search
    MAX_WORDS = 8
    NEAREST = 0.5 # pg_trgm word similarity of what was typed and an item's text, for a suggestion

    # What was typed, as the database splits an item's text into words (magpie_search_words): runs of letters and
    # digits, so "LF-11355" is lf and 11355.
    def self.words(query) = query.to_s.downcase.scan(/[[:alnum:]]+/).first(MAX_WORDS)

    def self.clean(query) = query.to_s.squish.first(200)

    # Each word starts a word of the item; a code running letters and digits together may also be split
    # ("lf11355" finds "LF-11355", whose words are lf and 11355).
    def self.tsquery(words)
      words.map do |word|
        parts = word.scan(/[[:alpha:]]+|[[:digit:]]+/)
        parts.size > 1 ? "(#{word}:* | (#{parts.map { |part| "#{part}:*" }.join(' & ')}))" : "#{word}:*"
      end.join(" & ")
    end

    # The exact matches within `scope` (Item.search).
    def self.exact(scope, query)
      query = clean(query)
      return scope if query.blank?
      words = words(query)
      candidates = Barcodes::Normalizer.lookup_candidates(query)
      # Within the organization the scope is limited to, the barcode and serial lookups run once and the database can
      # use an index for every condition; without one, they're checked for each item.
      org = organization_id(scope)
      within = org ? "organization_id = #{org}" : "organization_id = items.organization_id"
      conditions = [ "items.code = :code", "items.id = ANY(ARRAY(SELECT item_id FROM item_units WHERE #{within} AND lower(serial_number) = :serial))" ]
      conditions << "items.search_vector @@ to_tsquery('simple', :tsquery)" if words.any?
      conditions << "items.search_text ILIKE :like" if query.length >= 3 # shorter, it's in nearly everything
      conditions << "items.id = ANY(ARRAY(SELECT item_id FROM item_barcodes WHERE #{within} AND lookup_value IN (:candidates)))" if candidates.any?
      scope.where(conditions.join(" OR "), tsquery: tsquery(words), like: "%#{Item.sanitize_sql_like(query)}%",
                                           code: PublicCode.normalize(query), candidates:, serial: query.downcase)
    end

    def self.organization_id(scope)
      id = scope.where_values_hash["organization_id"]
      id.is_a?(Integer) ? id : nil
    end

    attr_reader :query

    def initialize(scope, query, membership: nil)
      @scope = scope
      @query = self.class.clean(query)
      @membership = membership
    end

    def blank? = query.blank?

    # Exact matches; or, when there are none, the matches for the corrected words.
    def results
      return @scope.none if blank?
      exact_found? || corrected_query.nil? ? exact : corrected
    end

    # What was searched instead ("oil filter" for "oil filtr"), when nothing matched as typed but that did.
    def corrected_query
      return @corrected_query if defined?(@corrected_query)
      @corrected_query = if blank? || exact_found? then nil
      else
        fixed = Vocabulary.for(self.class.organization_id(@scope)).correct(self.class.words(query))
        fixed if fixed && self.class.exact(@scope, fixed).exists?
      end
    end

    def corrected? = corrected_query.present?

    def count
      return 0 if blank?
      @count ||= exact_count.positive? ? exact_count : (corrected? ? corrected.count : 0)
    end

    # The results, the best first: the name, SKU or code as typed, then names starting with it, then the text as typed
    # anywhere, then the rest; within each, what the person searching used lately (the latest first), then by name.
    def ranked
      typed = corrected_query || query
      like = Item.sanitize_sql_like(typed)
      found = results
      used = nil
      if @membership
        found = found.joins("LEFT JOIN (#{StockHabits.new(@membership).recent_items.to_sql}) recently_used ON recently_used.item_id = items.id")
        used = "recently_used.used_at DESC NULLS LAST,"
      end
      found.reorder(Arel.sql(Item.sanitize_sql_array([ <<~SQL.squish, { lower: typed.downcase, code: PublicCode.normalize(typed), prefix: "#{like}%", like: "%#{like}%" } ])))
        CASE WHEN lower(items.name) = :lower OR lower(items.sku) = :lower OR items.code = :code THEN 0
             WHEN items.name ILIKE :prefix THEN 1
             WHEN items.search_text ILIKE :like THEN 2
             ELSE 3 END, #{used} items.name, items.id
      SQL
    end

    # When nothing matches, even corrected: the items whose names are nearest what was typed, the nearest first.
    def suggestions(limit: 3)
      return [] if blank? || query.length < 3 || count.positive?
      @suggestions ||= Item.transaction do
        # pg_trgm's <% (which its index answers) takes how alike from a setting: set for this query only.
        Item.connection.execute("SET LOCAL pg_trgm.word_similarity_threshold = #{NEAREST}")
        @scope.where("? <% items.search_text", query)
              .reorder(Arel.sql(Item.sanitize_sql_array([ "word_similarity(?, items.search_text) DESC, items.name, items.id", query ])))
              .limit(limit).to_a
      end
    end

    private

    def exact = @exact ||= self.class.exact(@scope, query)

    def corrected = @corrected ||= self.class.exact(@scope, corrected_query)

    def exact_count = @exact_count ||= exact.count

    # From the count when it was wanted anyway (the search page); otherwise one row is enough to know.
    def exact_found?
      @exact_found = @exact_count ? @exact_count.positive? : exact.exists? if @exact_found.nil?
      @exact_found
    end
  end
end
