# The public site (ADR-036, ADR-038).
module MarketingHelper
  PHONE_SIZE = [ 780, 1688 ].freeze
  DESKTOP_SIZE = [ 2560, 1600 ].freeze
  SHOTS_DIR = Rails.root.join("app/assets/images/marketing")

  # A real screenshot (app/assets/images/marketing, script/marketing_screenshots.rb)
  # in a plain frame: a phone, or a window with its three dots. When there's a
  # dark capture too (name-dark.webp), it follows the visitor's theme.
  def marketing_shot(shot, eager: false, class_name: nil, sizes: nil)
    width, height = shot.phone ? PHONE_SIZE : DESKTOP_SIZE
    light = "marketing/#{shot.name}.webp"
    dark = "marketing/#{shot.name}-dark.webp" if SHOTS_DIR.join("#{shot.name}-dark.webp").exist?
    theme = theme_attribute
    src = theme == "dark" && dark ? dark : light
    image = image_tag(src, alt: shot.alt, width:, height:, loading: (eager ? "eager" : "lazy"), decoding: "async", sizes:,
                      fetchpriority: (eager ? "high" : nil), class: "block w-full h-auto")
    image = tag.picture(tag.source(srcset: image_path(dark), media: "(prefers-color-scheme: dark)") + image) if dark && theme.nil?
    frame = shot.phone ? image : safe_join([ tag.div(tag.span + tag.span + tag.span, class: "shot-bar", aria: { hidden: true }), image ])
    tag.figure(frame, class: class_names(shot.phone ? "shot-phone" : "shot-window", class_name))
  end

  # A section's heading block: a small label, the heading and a sentence or two under it.
  def marketing_heading(id:, title:, eyebrow: nil, lede: nil, center: false, level: :h2)
    tag.div(class: class_names("max-w-3xl", "mx-auto text-center": center)) do
      safe_join([
        (tag.p(eyebrow, class: "eyebrow mb-3") if eyebrow),
        content_tag(level, title, id:, class: "display-lg"),
        (tag.p(lede, class: "mt-4 lede") if lede)
      ].compact)
    end
  end

  # The demo site's business picker, at one business's card. Nil when there's no demo site to link to.
  # The demo site's businesses when there is one, otherwise the shared demo account on the sign-in page (ADR-046).
  def marketing_demo_url(business = nil)
    base = Demo.enabled? ? "" : ENV["DEMO_SITE_URL"].presence&.chomp("/")
    return "#{base}/users/sign_in#{"#demo-#{business}" if business}" if base
    new_user_session_path(anchor: "demo-account-heading") if Demo::Account.enabled? && !user_signed_in?
  end

  # What a demo link says: one business by name on the demo site, or the one shared demo account.
  def marketing_demo_label(business = nil)
    return "Try the demo account" unless Demo.enabled? || ENV["DEMO_SITE_URL"].present?
    "Try #{business&.name || 'the demo'}"
  end

  def marketing_signup_path(use_case = nil) = new_user_registration_path(**(use_case ? { use_case: } : {}))

  # "Start free" on the public pages; someone already signed in gets back into the app instead of a sign-up page
  # that would only turn them away.
  def marketing_start_link(use_case = nil, label: "Start free", **html, &block)
    return link_to("Open the app", root_path, **html) if user_signed_in?
    block ? link_to(marketing_signup_path(use_case), **html, &block) : link_to(label, marketing_signup_path(use_case), **html)
  end

  # What a business type starts with (Organizations::Presets), for its page:
  # the big buttons on its frontline staff's Home, in its own words.
  def marketing_crew_buttons(preset)
    preset.crew_jobs.map do |key|
      case key
      when "count" then [ "Count", "clipboard-check" ]
      when "waste" then [ preset.write_off_profile[:label], "trash" ]
      when "use" then [ preset.use_profile[:label], CrewHelper::USE_ICONS.fetch(preset.use) ]
      when "pick" then [ "Pick an order", "list-checks" ]
      when "deliveries" then [ "Delivery arrived", "truck" ]
      when "move" then [ "Move stock", "arrow-right-left" ]
      when "restock" then [ "Restock my van", "refresh" ]
      when "checkout" then [ "Check out a tool", "log-out" ]
      when "checkin" then [ "Return a tool", "undo" ]
      when "find" then [ "Find an item", "search" ]
      end
    end.compact
  end

  # Its places, as a nested list: [name, kind, children].
  def marketing_places(places)
    tag.ul(class: "space-y-1.5") do
      safe_join(places.map do |name, _kind, children|
        tag.li do
          safe_join([
            tag.span(safe_join([ icon("map-pin", class: "size-4 text-accent-ink shrink-0"), name ]), class: "inline-flex items-center gap-2"),
            (tag.div(marketing_places(children), class: "mt-1.5 ml-2 pl-4 border-l border-line") if children.present?)
          ].compact)
        end
      end)
    end
  end

  # Structured data for search engines.
  def marketing_json_ld(data)
    tag.script(data.to_json.html_safe, type: "application/ld+json") # rubocop:disable Rails/OutputSafety
  end
end
