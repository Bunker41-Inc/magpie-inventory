module Organizations
  # Business types (ADR-034): what a new organization starts with (places,
  # categories, modules) and how its frontline staff work (the Crew role's name,
  # the buttons on their Home, what "waste" and "use" are called). Data only:
  # setup, roles and the crew screens read it, so a new industry is an entry
  # here plus any job it needs that doesn't exist yet.
  module Presets
    # What writing stock off is called, and why it happens, per kind of business.
    WRITE_OFFS = {
      "food" => { label: "Log waste", hint: "Expired, went bad, spilled or made wrong", question: "Why was it thrown out?", missing: "Choose why it was thrown out",
                  what: "What was thrown out?", today: "Thrown out today", reasons: %w[expired spoiled spilled made_wrong] },
      "beauty" => { label: "Log waste", hint: "Expired, went bad, spilled or damaged", question: "Why was it thrown out?", missing: "Choose why it was thrown out",
                    what: "What was thrown out?", today: "Thrown out today", reasons: %w[expired spoiled spilled damage] },
      "retail" => { label: "Damaged or missing", hint: "Damaged, lost or stolen", question: "What happened?", missing: "Choose what happened",
                    what: "What's damaged or missing?", today: "Written off today", reasons: %w[damage loss] },
      "general" => { label: "Damaged or lost", hint: "Damaged, lost or expired", question: "What happened?", missing: "Choose what happened",
                     what: "What was written off?", today: "Written off today", reasons: %w[damage loss expired] }
    }.freeze

    # What taking stock out to use is called.
    USES = {
      "job" => { label: "Use on a job", hint: "Parts and materials that went into a job" },
      "service" => { label: "Use for a service", hint: "Back-bar products used on a client" },
      "general" => { label: "Use stock", hint: "Take stock out for use" }
    }.freeze

    Preset = Data.define(:key, :label, :icon, :places, :categories, :starter_features, :legacy_features,
                         :crew_name, :crew_jobs, :invite_crew, :write_off, :use) do
      def write_off_profile = WRITE_OFFS.fetch(write_off)
      def use_profile = USES.fetch(use)
    end

    def self.build(key, label:, icon:, places: [], categories: [], starter: [], legacy: nil, crew_name: "Crew",
                   crew_jobs: %w[count deliveries move find], invite_crew: false, write_off: "general", use: "general")
      Preset.new(key:, label:, icon:, places:, categories:, starter_features: starter, legacy_features: legacy || starter,
                 crew_name:, crew_jobs:, invite_crew:, write_off:, use:)
    end

    # In the order the setup screen shows them.
    ALL = [
      build("small_business", label: "Small business", icon: "building-store",
            places: [ [ "Main location", "building" ] ], categories: [ "Products", "Supplies" ], legacy: %w[purchasing],
            crew_jobs: %w[count deliveries move waste find]),
      build("retail", label: "Retail", icon: "cart",
            places: [ [ "Store", "store", [ [ "Sales floor", "area" ], [ "Back room", "room" ] ] ] ], categories: [ "Products" ],
            legacy: %w[purchasing], crew_name: "Store staff", crew_jobs: %w[count deliveries move waste find],
            invite_crew: true, write_off: "retail"),
      build("apparel", label: "Clothing & shoes", icon: "shirt",
            places: [ [ "Store", "store", [ [ "Sales floor", "area" ], [ "Stockroom", "room" ] ] ] ],
            categories: [ "Tops", "Bottoms", "Dresses", "Outerwear", "Shoes", "Accessories" ],
            crew_name: "Store staff", crew_jobs: %w[count deliveries move waste find], invite_crew: true, write_off: "retail"),
      build("cafe", label: "Café or coffee shop", icon: "coffee",
            places: [ [ "Café", "store", [ [ "Back room", "room" ], [ "Fridge", "room" ], [ "Freezer", "room" ], [ "Front counter", "area" ] ] ] ],
            categories: [ "Milk & dairy", "Coffee & tea", "Syrups & sauces", "Food", "Cups & lids", "Cleaning" ],
            starter: %w[lots], legacy: %w[purchasing lots], crew_jobs: %w[count waste deliveries move find], invite_crew: true, write_off: "food"),
      build("food_service", label: "Restaurant or kitchen", icon: "utensils",
            places: [ [ "Kitchen", "room", [ [ "Walk-in cooler", "room" ], [ "Freezer", "room" ], [ "Dry storage", "room" ] ] ], [ "Bar", "room" ] ],
            categories: [ "Food", "Drinks", "Supplies" ], starter: %w[lots], legacy: %w[purchasing lots],
            crew_jobs: %w[count waste deliveries move find], invite_crew: true, write_off: "food"),
      build("salon_spa", label: "Salon & spa", icon: "scissors",
            places: [ [ "Salon", "store", [ [ "Back bar", "area" ], [ "Retail shelf", "area" ], [ "Storage", "room" ] ] ] ],
            categories: [ "Retail products", "Colour", "Back bar", "Treatment supplies", "Disposables", "Linens" ],
            starter: %w[lots], crew_name: "Service staff", crew_jobs: %w[count use waste deliveries find], invite_crew: true,
            write_off: "beauty", use: "service"),
      build("warehouse", label: "Warehouse", icon: "building-warehouse",
            places: [ [ "Warehouse", "warehouse", [ [ "Receiving", "area" ], [ "Aisle 1", "aisle", [ [ "Shelf A", "shelf" ], [ "Shelf B", "shelf" ] ] ], [ "Shipping", "area" ] ] ] ],
            starter: %w[lots], legacy: %w[purchasing lots], crew_name: "Floor staff",
            crew_jobs: %w[count deliveries move find], invite_crew: true),
      build("trades", label: "Plumbing, HVAC & electrical", icon: "truck",
            places: [ [ "Shop", "building", [ [ "Shelves", "area" ] ] ], [ "Van 1", "vehicle" ], [ "Van 2", "vehicle" ] ],
            categories: [ "Fittings", "Pipe & wire", "Valves & controls", "Consumables", "Tools" ],
            starter: %w[checkouts], crew_name: "Technician", crew_jobs: %w[count use restock checkout find], invite_crew: true, use: "job"),
      build("construction", label: "Construction", icon: "helmet",
            places: [ [ "Yard", "building" ], [ "Truck 1", "vehicle" ], [ "Job site", "job_site" ] ],
            categories: [ "Lumber", "Fasteners", "Concrete & masonry", "Electrical", "Tools", "Safety gear" ],
            starter: %w[checkouts], crew_name: "Field crew", crew_jobs: %w[count use checkout checkin find], invite_crew: true, use: "job"),
      build("auto_repair", label: "Auto repair & body", icon: "car",
            places: [ [ "Shop", "building", [ [ "Parts room", "room" ], [ "Bays", "area" ], [ "Paint booth", "room" ] ] ] ],
            categories: [ "Brakes", "Filters", "Fluids", "Body & paint", "Electrical", "Tires" ],
            crew_name: "Technician", crew_jobs: %w[count use deliveries checkout find], invite_crew: true, use: "job"),
      build("tools_equipment", label: "Tools & equipment", icon: "wrench",
            places: [ [ "Shop", "building" ], [ "Truck 1", "vehicle" ] ], categories: [ "Power tools", "Hand tools", "Safety gear" ],
            starter: %w[serials], legacy: %w[checkouts serials], crew_jobs: %w[count checkout checkin move find]),
      build("facilities", label: "Facilities & maintenance", icon: "building",
            places: [ [ "Maintenance shop", "building" ], [ "Truck 1", "vehicle" ] ], categories: [ "Filters", "Electrical", "Plumbing", "Cleaning" ],
            legacy: %w[purchasing checkouts], crew_name: "Technician", crew_jobs: %w[count use restock move find], invite_crew: true, use: "job"),
      build("office_supplies", label: "Office supplies", icon: "file",
            places: [ [ "Office", "building", [ [ "Supply closet", "room" ] ] ] ], categories: [ "Paper", "Printer supplies", "Kitchen" ],
            legacy: %w[checkouts purchasing], crew_jobs: %w[count use deliveries find]),
      build("general", label: "General inventory", icon: "package", places: [ [ "Main location", "building" ] ])
    ].index_by(&:key).freeze

    def self.fetch(key) = ALL.fetch(key.to_s) { ALL.fetch("general") }
    def self.keys = ALL.keys

    # Kinds of place that are the business's own premises, and ones that sit apart from them.
    PREMISES = %w[building store warehouse].freeze
    APART = %w[vehicle job_site].freeze

    # The places a new organization starts with (ADR-072), as [name, kind, children]: one named after the business, so
    # stock always has a home. With the examples, the business type's places go inside it (its premises, like Café or
    # Shop, become it), and vans, trucks and job sites beside it.
    def self.starting_places(key, name:, examples:)
      preset = fetch(key)
      first = preset.places.first
      main, inside, apart =
        if PREMISES.include?(first&.second)
          [ [ name, first.second ], Array(first.third), preset.places.drop(1) ]
        else
          [ [ name, "building" ], *preset.places.partition { |(_, kind)| !APART.include?(kind) } ]
        end
      return [ [ *main, [] ] ] unless examples
      # A business called "Van 1" keeps one Van 1.
      [ [ *main, inside ], *apart.reject { |(other)| other.casecmp?(name.to_s) } ]
    end

    # What ticking "Add example places" adds, in words, for the setup screen: "Bean There Café › Back room, Fridge,
    # Freezer and Front counter, with categories to match. Without them, you start with one place: Bean There Café."
    def self.starting_places_hint(key, name:)
      (_, _, inside), *apart = starting_places(key, name:, examples: true)
      words = ->(places) { places.map(&:first).to_sentence(last_word_connector: " and ") }
      places = [ ("#{name} › #{words.(inside)}" if inside.any?), ("plus #{words.(apart)}" if apart.any?) ].compact.join(", ")
      places = "#{name}, #{places}" if inside.empty? && apart.any?
      categories = fetch(key).categories.any?
      alone = "start with one place: #{name}."
      return "#{categories ? 'Categories to match. Either way, you' : 'You'} #{alone}" if places.empty?
      "#{places}#{', with categories to match' if categories}. Without them, you #{alone}"
    end
  end
end
