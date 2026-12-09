module Demo
  # Wipes the demo site and builds it again (ADR-035): every example business
  # from db/seeds.rb, then Kestrel Steel. Runs nightly (DemoResetJob) and by
  # hand (bin/rails demo:reset). Only with DEMO_SITE=1, and outside development
  # only on a database whose name says "demo", so it can't empty the real site.
  class Reset
    class Error < StandardError; end

    # Error reports survive the nightly rebuild, so problems on the demo site can still be looked into.
    KEEP = %w[schema_migrations ar_internal_metadata solid_errors solid_errors_occurrences].freeze

    def self.call(**) = new(**).call

    def initialize(kestrel_items: Integer(ENV.fetch("DEMO_KESTREL_ITEMS", "30000")), out: $stdout)
      @kestrel_items, @out = kestrel_items, out
    end

    def call
      raise Error, "The demo reset only runs with DEMO_SITE=1." unless Demo.enabled?
      database = ActiveRecord::Base.connection.current_database
      raise Error, "Refusing to wipe #{database}: a demo site's database name must include \"demo\"." unless Rails.env.local? || database.include?("demo")
      wipe
      load Rails.root.join("db/seeds.rb")
      kestrel
      Organization.find_each { |organization| Inventory::Forecast.refresh!(organization) } # usage rates (ADR-078), not waiting for the night
      @out.puts "Demo site rebuilt."
    end

    private

    def wipe
      ActiveStorage::Blob.find_each do |blob|
        blob.service.delete(blob.key)
      rescue StandardError
        nil
      end
      connection = ActiveRecord::Base.connection
      connection.truncate_tables(*(connection.tables - KEEP)) # one TRUNCATE for every table, so foreign keys hold
      Rails.cache.clear
    end

    def kestrel
      return if @kestrel_items.zero?
      require Rails.root.join("db/seeds/heavy_diesel").to_s
      HeavyDieselSeed.new(items: @kestrel_items, out: @out).run
    end
  end
end
