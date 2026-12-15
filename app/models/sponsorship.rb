# The founding sponsorship program (ADR-097), shown at /sponsors: the levels, what the money supports, what's there
# today and what's planned, the questions, and the sponsors who have signed. Organizations sponsor Bunker41 Inc.'s work
# on Magpie; it's not a donation, an investment or a purchase, and it buys no control over the project.
#
# Every "today" claim here is something the product does now (Marketing, docs/HAND_SCANNERS.md); every "planned" item
# is in REMAINING_WORK. Keep them that way: no hardware is named as working until it has been tried on a real device.
module Sponsorship
  CURRENCY = "CAD"

  Tier = Data.define(:key, :name, :amount, :summary, :benefits, :includes) do
    # The tier this one builds on ("Everything in …"), or nil.
    def included = includes && Sponsorship.tier(includes)
  end

  TIERS = [
    Tier.new("community", "Community Sponsor", 1_000,
             "For organizations that want to back open inventory software.",
             [ "Recognition on the #{Brand.name} sponsorship page", "An annual development report",
               "Recognition as a supporter of open source inventory technology" ], nil),
    Tier.new("supporting", "Supporting Partner", 5_000,
             "For organizations that want to follow the work closely and give feedback on it.",
             [ "Prominent sponsor recognition", "Quarterly development and roadmap updates", "Opportunities to give feedback" ],
             "community"),
    Tier.new("technology", "Technology Partner", 10_000,
             "For hardware and software companies that want to work with the #{Brand.name} team directly.",
             [ "Opportunities to collaborate on hardware or software integrations", "Compatibility testing opportunities",
               "Joint announcements, where both sides agree", "Direct contact with the #{Brand.name} development team" ],
             "supporting"),
    Tier.new("patron", "Founding Patron", 25_000,
             "For organizations making a major, long-term commitment to open inventory technology.",
             [ "Permanent recognition as a founding patron, on agreed recognition terms", "Strategic roadmap discussions",
               "Direct access to the founder", "Opportunities to support major development work" ],
             "technology")
  ].freeze

  # What someone can choose as their level on the form: a tier, a custom partnership, or not sure yet.
  LEVELS = { **TIERS.to_h { |tier| [ tier.key, tier.name ] }, "custom" => "Custom partnership", "undecided" => "Not sure yet" }.freeze

  # What kind of support they're interested in (more than one can be ticked).
  INTERESTS = {
    "financial" => "Financial sponsorship",
    "hardware" => "Hardware or equipment for testing",
    "infrastructure" => "Infrastructure support or credits",
    "integration" => "Working together on an integration",
    "custom" => "A custom or multi-year partnership"
  }.freeze

  # The terms every level shares, said once under the levels.
  TERMS = [
    "Sponsorship doesn't provide equity, ownership, exclusivity or control over the project's technical direction.",
    "Integration work is agreed in writing for each partnership. Sponsorship alone doesn't guarantee it.",
    "Amounts are yearly, in Canadian dollars, before any taxes that apply."
  ].freeze

  # The vision, one part at a time: what's there today and what's planned. Nothing in "today" is future work.
  Capability = Data.define(:name, :today, :planned)

  CAPABILITIES = [
    Capability.new("Open source inventory management",
                   "Counting, stock at every site, moves, ordering and receiving, check-outs and reports, under the AGPL.",
                   "Assigned jobs, merging duplicate items and counting by value, as teams using #{Brand.name} ask for them."),
    Capability.new("On every device",
                   "Any browser, installed to the home screen like an app, and apps for iPhone, iPad and Android. Counting keeps working with no signal.",
                   "Face ID and fingerprint unlock, and push notifications in the apps."),
    Capability.new("Scanners",
                   "Any phone's camera. Scanners that type like a keyboard go through one shared path, and a generic Bluetooth scanner has been tried on the web and in both apps.",
                   "Trying USB scanners and rugged handhelds' built-in scanners on real devices, and connecting manufacturers' scanners directly where keyboard mode isn't enough."),
    Capability.new("Labels",
                   "QR codes or barcodes for items and places, on Avery sheets or label printer rolls, as PDFs.",
                   "DYMO and Brother label printers, printing from the Android app, and more on each label."),
    Capability.new("Open APIs and integrations",
                   "A documented REST API and signed webhooks, and imports from spreadsheets, Sortly, Trakr and Shopify exports, and till sales.",
                   "QuickBooks Online, starting when a team using #{Brand.name} needs it, and guides for building on the API."),
    Capability.new("Your data",
                   "Export everything at any time: every record, photo and file, with an Excel workbook. Or run it on your own server.",
                   "It stays that way: the licence keeps the code open for anyone to run."),
    Capability.new("Community",
                   "Public code, a public changelog for every version, and GitHub issues open to anyone for bugs, ideas and accessibility barriers.",
                   "Accepting contributions from outside the project, once a contributor agreement is in place.")
  ].freeze

  # The next twelve months, by theme, without dates. "groundwork": some of it is built already, and the rest is planned.
  RoadmapItem = Data.define(:title, :body, :groundwork)
  RoadmapTheme = Data.define(:name, :items)

  ROADMAP = [
    RoadmapTheme.new("Hardware", [
      RoadmapItem.new("Professional scanners",
                      "Try USB scanners and rugged handhelds on real devices before saying they work, and connect manufacturers' scanners directly where keyboard mode isn't enough.",
                      true),
      RoadmapItem.new("Label printers", "DYMO and Brother printers, printing from the Android app, and more on each label.", false)
    ]),
    RoadmapTheme.new("Scale and reliability", [
      RoadmapItem.new("Large inventories", "Faster review of counts with tens of thousands of lines, and load tests of the hosted service.", false),
      RoadmapItem.new("Uptime", "Outside monitoring of magpieinventory.com, on top of the error reports it already sends.", true)
    ]),
    RoadmapTheme.new("Developers", [
      RoadmapItem.new("Integration tooling", "Guides and examples for the REST API and webhooks, and QuickBooks Online when a team needs it.", true),
      RoadmapItem.new("Developer documentation", "How to run, change and build on #{Brand.name}, written for people who haven't seen the code.", false)
    ]),
    RoadmapTheme.new("Community", [
      RoadmapItem.new("Contributions", "A contributor agreement, then pull requests from outside the project.", false),
      RoadmapItem.new("Accessibility", "Testing the main tasks with people who use VoiceOver, NVDA, JAWS and TalkBack, on top of the automated checks.", true)
    ])
  ].freeze

  # What the money pays for.
  SUPPORTS = [
    [ "code", "Full-time development and maintenance", "The people who build, fix and look after #{Brand.name}, year after year." ],
    [ "scan", "Hardware integrations", "Connecting scanners, printers and handhelds, and trying them on real devices." ],
    [ "shield", "Security and reliability", "Updates, reviews and fixes that keep people's records safe." ],
    [ "cloud-check", "Infrastructure and testing", "Servers, test devices and the automated tests behind every release." ],
    [ "file", "Documentation", "Guides for the people who use #{Brand.name} and for developers who build on it." ],
    [ "users", "Accessibility and usability", "Screens that work for everyone, tested with the people who use them." ],
    [ "message", "Community", "Answering issues, and opening the project to outside contributions." ],
    [ "history", "Long-term sustainability", "Keeping #{Brand.name} open and maintained for the businesses that rely on it." ]
  ].freeze

  def self.tier(key) = TIERS.find { |tier| tier.key == key.to_s }

  # The questions on the page, also its FAQPage structured data.
  def self.faq
    hosted = " #{Brand.name} as we host it is free during the beta, with at least #{Beta.notice_days} days' notice before anything costs money." if Beta.enabled?
    [
      [ "Is #{Brand.name} free and open source?",
        "Yes. The code is public under the GNU AGPL, and anyone can run it on their own server, with every feature, at no cost.#{hosted}" ],
      [ "Why does an open source project need funding?",
        "The code is free to use, but not free to make. Development, maintenance, security fixes, testing on real hardware, " \
        "servers and support all take people's time. Sponsorship pays for that work, so #{Brand.name} can stay open and keep improving." ],
      [ "Does sponsorship provide ownership or equity?",
        "No. Sponsorship provides no equity, shares, ownership, exclusivity or control over the project. It's an agreement for " \
        "recognition and, at some levels, collaboration." ],
      [ "Can we sponsor a specific hardware integration?",
        "You can propose one. What gets built, and when, is agreed in writing before work starts, and sponsorship alone doesn't " \
        "guarantee it. Integrations are part of #{Brand.name}, so they're open source and available to everyone. We only say a " \
        "device works once it has been tried on the real thing." ],
      [ "Can we contribute equipment instead of money?",
        "Yes. Scanners, label printers and rugged handhelds help us test with real hardware before we say anything works with it. " \
        "Tell us what you have in mind in the form." ],
      [ "Can we become a multi-year sponsor?",
        "Yes. Multi-year sponsorships, larger commitments and infrastructure credits are arranged as custom partnerships. Choose " \
        "\"Custom partnership\" in the form." ],
      [ "Who administers sponsorship funds?",
        "Bunker41 Inc., the Canadian software company in Sault Ste. Marie, Ontario, that develops and maintains #{Brand.name}. " \
        "There's no separate #{Brand.name} foundation." ],
      [ "Is sponsorship a charitable donation?",
        "No. Bunker41 Inc. isn't a registered charity or a non-profit, so sponsorship isn't a charitable donation and we can't " \
        "issue donation receipts. Ask your accountant how to treat it." ],
      [ "Can sponsors influence the development roadmap?",
        "Supporting Partners and above give feedback and get quarterly roadmap updates, and Founding Patrons take part in strategic " \
        "roadmap discussions. Decisions stay with the #{Brand.name} team, weighed against what the teams using it need, and the " \
        "code and changelog stay public." ],
      [ "How do we become a founding sponsor?",
        "Send the form on this page. We'll reply by email to arrange a conversation, then agree the level, recognition and " \
        "anything else in writing. There's nothing to pay on this site." ]
    ]
  end

  # Sponsors whose agreements are signed and who have agreed to how they're named (config/sponsors.yml), highest level
  # first. Empty until the first one: the page shows no placeholder sponsors.
  Sponsor = Data.define(:name, :tier, :url, :logo, :since) do
    def tier_details = Sponsorship.tier(tier)
  end

  SPONSORS_FILE = Rails.root.join("config/sponsors.yml")

  def self.sponsors(file = SPONSORS_FILE)
    entries = YAML.safe_load_file(file, permitted_classes: [ Date ]).fetch("sponsors") || []
    order = TIERS.map(&:key).reverse
    entries.map { |entry| Sponsor.new(**entry.symbolize_keys.slice(*Sponsor.members).reverse_merge(url: nil, logo: nil, since: nil)) }
           .sort_by { |sponsor| [ order.index(sponsor.tier) || order.size, sponsor.since || Date.new(9999), sponsor.name ] }
  end
end
