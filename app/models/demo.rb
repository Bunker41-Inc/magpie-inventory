# The public demo site (ADR-035): a separate deployment with DEMO_SITE=1,
# where prospects sign in to example businesses with one tap. Logins are
# shared, so anything that could lock others out, reach real people or spend
# money is turned off (DemoSite), and the data is wiped and rebuilt every
# night (Demo::Reset). Never set DEMO_SITE on the real site.
module Demo
  PASSWORD = "demo password 123"
  RESET_TIME = "3am Eastern"

  Login = Data.define(:key, :label, :email)
  Business = Data.define(:key, :name, :description, :icon, :logins)

  BUSINESSES = [
    Business.new("kestrel", "Kestrel Steel", "Heavy equipment stores: 30,000 parts, every module, two months of history", "building-warehouse",
                 [ Login.new("owner", "Owner", "demo@example.com"), Login.new("lead", "Stores lead", "stores.lead@example.com"),
                   Login.new("mechanic", "Mechanic", "mechanic.marc@example.com") ]),
    Business.new("cafe", "Corner Café", "Café or coffee shop", "coffee",
                 [ Login.new("owner", "Owner", "cafe.owner@example.com"), Login.new("crew", "Crew", "cafe.crew@example.com") ]),
    Business.new("plumbing", "Northside Plumbing", "Plumbing, HVAC & electrical", "truck",
                 [ Login.new("owner", "Owner", "plumbing.owner@example.com"), Login.new("tech", "Technician", "plumbing.tech@example.com") ]),
    Business.new("salon", "Bloom Salon & Spa", "Salon & spa", "scissors",
                 [ Login.new("owner", "Owner", "salon.owner@example.com"), Login.new("stylist", "Stylist", "salon.stylist@example.com") ]),
    Business.new("clothing", "Thread & Co", "Clothing & shoes", "shirt",
                 [ Login.new("owner", "Owner", "clothing.owner@example.com"), Login.new("staff", "Store staff", "clothing.staff@example.com") ]),
    Business.new("hardware", "Demo Hardware Co", "Tools & equipment", "wrench", [ Login.new("owner", "Owner", "demo@example.com") ])
  ].freeze

  module_function

  def enabled? = ENV["DEMO_SITE"] == "1"

  def find(business_key, login_key)
    business = BUSINESSES.find { |b| b.key == business_key.to_s } or return
    login = business.logins.find { |l| l.key == login_key.to_s } or return
    [ business, login ]
  end
end
