class SearchEveryNumberAndSortPlacesNaturally < ActiveRecord::Migration[8.1]
  # Finding things (ADR-073). Search covers every number an item goes by: the vendor's part number, other part numbers
  # and the text of custom fields join the words searched (search_vector), and search_text holds the name, SKU and
  # those numbers, for finding part of a code and the nearest names with pg_trgm. Punctuation separates words the way
  # the search box splits what's typed ("LF-11355" is lf and 11355, not lf and -11355), and a code that runs letters
  # and digits together is also its parts (HD100391 is hd100391, hd and 100391), so a part number is found with its
  # dashes or without. Places sort naturally ("Aisle 2" before "Aisle 10") by magpie_natural_key.
  def up
    execute <<~SQL
      CREATE FUNCTION public.magpie_item_codes(vendor_sku character varying, part_numbers character varying[], custom_fields jsonb)
        RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE
        RETURN concat_ws(' ', vendor_sku, array_to_string(part_numbers, ' '),
          (SELECT string_agg(value #>> '{}', ' ') FROM jsonb_path_query(custom_fields, '$.* ? (@.type() == "string")') AS value));

      CREATE FUNCTION public.magpie_search_words(words text)
        RETURNS tsvector LANGUAGE sql IMMUTABLE PARALLEL SAFE
        RETURN (SELECT to_tsvector('simple'::regconfig, w || ' ' || regexp_replace(w, '([[:alpha:]])(?=[[:digit:]])|([[:digit:]])(?=[[:alpha:]])', '\\1\\2 ', 'g'))
                FROM regexp_replace(coalesce(words, ''), '[[:punct:]]+', ' ', 'g') AS w);

      CREATE FUNCTION public.magpie_natural_key(name text)
        RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE
        RETURN coalesce((SELECT string_agg(CASE WHEN r.part[1] ~ '^[0-9]' THEN lpad(length(ltrim(r.part[1], '0'))::text, 3, '0') || ltrim(r.part[1], '0')
                                                ELSE lower(r.part[1]) END, '' ORDER BY r.n)
                         FROM regexp_matches(name, '[0-9]+|[^0-9]+', 'g') WITH ORDINALITY AS r(part, n)), '');
    SQL

    remove_index :items, :search_vector
    remove_column :items, :search_vector
    add_column :items, :search_vector, :virtual, type: :tsvector, stored: true, as: <<~SQL.squish
      setweight(public.magpie_search_words(coalesce(name, '') || ' ' || coalesce(sku, '')), 'A') ||
      setweight(public.magpie_search_words(public.magpie_item_codes(vendor_sku, part_numbers, custom_fields)), 'B') ||
      setweight(public.magpie_search_words(description), 'C') ||
      setweight(public.magpie_search_words(notes), 'D')
    SQL
    add_column :items, :search_text, :virtual, type: :text, stored: true, as: <<~SQL.squish
      coalesce(name, '') || ' ' || coalesce(sku, '') || ' ' || public.magpie_item_codes(vendor_sku, part_numbers, custom_fields)
    SQL
    add_index :items, :search_vector, using: :gin
    add_index :items, :search_text, using: :gin, opclass: :gin_trgm_ops, name: "index_items_on_search_text_trgm"
  end

  def down
    remove_index :items, name: "index_items_on_search_text_trgm"
    remove_column :items, :search_text
    remove_index :items, :search_vector
    remove_column :items, :search_vector
    add_column :items, :search_vector, :virtual, type: :tsvector, stored: true, as: <<~SQL.squish
      setweight(to_tsvector('simple', coalesce(name, '')), 'A') ||
      setweight(to_tsvector('simple', coalesce(sku, '')), 'A') ||
      setweight(to_tsvector('simple', coalesce(description, '')), 'C') ||
      setweight(to_tsvector('simple', coalesce(notes, '')), 'D')
    SQL
    add_index :items, :search_vector, using: :gin
    execute <<~SQL
      DROP FUNCTION public.magpie_item_codes(character varying, character varying[], jsonb);
      DROP FUNCTION public.magpie_search_words(text);
      DROP FUNCTION public.magpie_natural_key(text);
    SQL
  end
end
