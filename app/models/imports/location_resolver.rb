module Imports
  # Works out which place a row's location path means, for the preview
  # (Validate) and the import (Run) alike.
  #
  # People build "Warehouse › Shelf A1" by hand and then import a file whose
  # Bin column just says "Shelf A1". So the first name in a path is looked for
  # at the top level, and then anywhere: one exact match is that place. When
  # it's in more than one place, the rest of the path decides ("Aisle 01 /
  # Shelf B" is the Aisle 01 with a Shelf B), then the site the import puts
  # things in; otherwise it's a problem for the row (which Shelf A1?).
  # Whatever is left of the path below the place found is created, each with
  # a kind guessed from its name (Location.guess_kind), not "Building" for a
  # shelf. A path found nowhere goes inside the site (a "Walk-in cooler" in
  # the café, not beside it), unless its name says it's a place of its own:
  # a van, a warehouse, a store.
  class LocationResolver
    Result = Data.define(:location, :parent, :missing, :error) do
      def new? = missing.any?

      def label
        known = location || parent
        names = [ known&.path_name, *missing ].compact
        names.join(" › ") + (new? ? " (new)" : "")
      end

      # The names from the top, for adding rows up by place.
      def names = [ *(location || parent)&.path&.map(&:name), *missing ]
    end

    # Kinds that sit beside the business, not inside it (ADR-072).
    OWN_PLACE_KINDS = %w[vehicle job_site warehouse store building].freeze

    # Where new places go: the site of the place quantities are put in, else the
    # organization's only site (top-level place that isn't a vehicle or job site).
    def self.site_for(org, default_location_id = nil)
      default = org.locations.active.find_by(id: default_location_id) if default_location_id
      root = default && (default.parent_id ? org.locations.find_by(id: default.ancestor_ids.first) : default)
      return root if root && !root.kind.in?(%w[vehicle job_site])
      sites = org.locations.active.roots.where.not(kind: %w[vehicle job_site]).limit(2).to_a
      sites.first if sites.one?
    end

    attr_reader :site

    def initialize(org, site: nil)
      @org = org
      @site = site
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
      top = @org.locations.where(parent_id: nil).find_by("lower(name) = ?", first.downcase)
      anchors = top ? [ top ] : @org.locations.active.where("lower(name) = ?", first.downcase).limit(20).to_a
      return Result.new(location: nil, parent: nest_under(first), missing: path, error: nil) if anchors.empty?
      return descend(anchors.first, rest) if anchors.one?

      # In more than one place: the one where the whole path is, then the one in the site.
      results = anchors.map { |anchor| descend(anchor, rest) }
      found = results.select(&:location)
      found = results if found.empty?
      return found.first if found.one?
      in_site = @site ? found.select { |r| (r.location || r.parent).then { |l| l.id == @site.id || l.ancestor_ids.include?(@site.id) } } : []
      return in_site.first if in_site.one?

      paths = Location.path_names(anchors).values.first(3).join("; ")
      Result.new(location: nil, parent: nil, missing: [], error: "“#{first}” could be more than one place (#{paths}). Put the full path in the file, like #{anchors.first.path_name}")
    end

    def descend(anchor, rest)
      node = anchor
      rest.each_with_index do |name, index|
        child = @org.locations.where(parent: node).find_by("lower(name) = ?", name.downcase)
        return Result.new(location: nil, parent: node, missing: rest[index..], error: nil) unless child
        node = child
      end
      Result.new(location: node, parent: node.parent, missing: [], error: nil)
    end

    def nest_under(name)
      @site unless Location.guess_kind(name, parent: @site).in?(OWN_PLACE_KINDS)
    end
  end
end
