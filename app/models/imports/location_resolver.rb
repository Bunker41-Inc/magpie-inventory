module Imports
  # Works out which place a row's location path means, for the preview
  # (Validate) and the import (Run) alike.
  #
  # People build "Warehouse › Shelf A1" by hand and then import a file whose
  # Bin column just says "Shelf A1". So the first name in a path is looked for
  # at the top level, and then anywhere: one exact match is that place, more
  # than one is a problem for the row (which Shelf A1?). Whatever is left of
  # the path below the place found is created, each with a kind guessed from
  # its name (Location.guess_kind), not "Building" for a shelf.
  class LocationResolver
    Result = Data.define(:location, :parent, :missing, :error) do
      def new? = missing.any?

      def label
        known = location || parent
        names = [ known&.path_name, *missing ].compact
        names.join(" › ") + (new? ? " (new)" : "")
      end
    end

    def initialize(org)
      @org = org
      @cache = {}
    end

    def resolve(path)
      path = clean(path)
      @cache[path] ||= walk(path)
    end

    # The place for the path, creating what's missing.
    def find_or_create(path)
      result = resolve(path)
      raise Inventory::Ledger::InvalidLine, result.error if result.error
      return result.location if result.location

      created = result.missing.inject(result.parent) do |parent, name|
        @org.locations.create!(name: name.first(100), parent:, kind: Location.guess_kind(name, parent:))
      end
      @cache[clean(path)] = Result.new(location: created, parent: created.parent, missing: [], error: nil)
      created
    end

    private

    def clean(path) = Array(path).map { |name| name.to_s.strip }.compact_blank

    def walk(path)
      return Result.new(location: nil, parent: nil, missing: [], error: nil) if path.empty?

      first, *rest = path
      anchor = @org.locations.where(parent_id: nil).find_by("lower(name) = ?", first.downcase)
      unless anchor
        matches = @org.locations.active.where("lower(name) = ?", first.downcase).limit(4).to_a
        if matches.size > 1
          paths = Location.path_names(matches).to_h.values.first(3).join("; ")
          return Result.new(location: nil, parent: nil, missing: [], error: "“#{first}” could be more than one place (#{paths}). Put the full path in the file, like #{matches.first.path_name}")
        end
        anchor = matches.first
      end
      return Result.new(location: nil, parent: nil, missing: path, error: nil) unless anchor

      node = anchor
      rest.each_with_index do |name, index|
        child = @org.locations.where(parent: node).find_by("lower(name) = ?", name.downcase)
        return Result.new(location: nil, parent: node, missing: rest[index..], error: nil) unless child
        node = child
      end
      Result.new(location: node, parent: node.parent, missing: [], error: nil)
    end
  end
end
