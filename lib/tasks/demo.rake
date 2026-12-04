namespace :demo do
  desc "Add Kestrel Steel, a made-up 30,000-part heavy diesel stores with two months of history, to the demo login (ITEMS=n, REPLACE=1)"
  task large: :environment do
    abort "The large demo is for development and the demo site only." if Rails.env.production? && !Demo.enabled?
    require Rails.root.join("db/seeds/heavy_diesel").to_s
    HeavyDieselSeed.new(items: Integer(ENV.fetch("ITEMS", "30000")), replace: ENV["REPLACE"].present?).run
  end

  desc "Create the shared demo account (demo@example.com) or put it back as it started, with fresh example data (DEMO_ACCOUNT=1 only; runs nightly)"
  task account: :environment do
    abort "The demo account is only on with DEMO_ACCOUNT=1 (ADR-046)." unless Demo::Account.enabled?
    Demo::Account.reset!(out: $stdout)
  rescue Demo::Account::Error => e
    abort e.message
  end

  desc "Wipe the demo site and build every example business and Kestrel Steel again (DEMO_SITE=1 only; runs nightly)"
  task reset: :environment do
    Demo::Reset.call
  rescue Demo::Reset::Error => e
    abort e.message
  end
end
