module ApplicationHelper
  # The installed web app draws under the status bar (viewport-fit=cover) and
  # pads itself with env(safe-area-inset-*). In the native apps the web view
  # runs under the native title and tab bars, and with cover WebKit leaves the
  # page's top under the title bar; without it, WebKit keeps content clear.
  # The native apps don't zoom either (ADR-094): a pinch, or quick taps on the
  # counter's keys, zoomed the screen like a web page. Browsers still zoom.
  def viewport_meta_tag
    tag.meta(name: "viewport", content: [ "width=device-width,initial-scale=1",
                                           (native_app? ? "maximum-scale=1,user-scalable=no" : "viewport-fit=cover") ].join(","))
  end

  # In the native apps the <title> is the title bar text: the page's own short
  # heading (see page_header and settings_title), without the brand. Browsers
  # and the installed web app show "Page · Magpie".
  def document_title
    if native_app?
      @native_title.presence || content_for(:title).presence || Brand.name
    else
      safe_join([ content_for(:title), Brand.name ].compact_blank, " · ")
    end
  end

  # A settings page's heading. The native apps show it in the title bar instead.
  def settings_title(text, css: nil)
    @native_title ||= text
    tag.h2(text, class: [ "text-xl font-semibold native-sr-only", css ].compact.join(" "))
  end

  # data: for filters, toggles and a list's pages. In the native apps every
  # Turbo visit pushes a new screen; these update the screen in place instead
  # (a replace visit). The web keeps a history entry for each.
  def in_place_visit
    native_app? ? { turbo_action: "replace" } : {}
  end

  # Forms open as modals in the native apps, where Done already cancels.
  def cancel_link_to(name, path, **options)
    link_to(name, path, **options) unless native_app?
  end

  def theme_attribute
    theme = current_user&.theme
    %w[light dark].include?(theme) ? theme : nil
  end

  # Sidebar/More navigation, filtered by permission and enabled features.
  def primary_navigation
    return crew_navigation if crew_screens?
    nav = [
      { label: "Home", path: dashboard_path, icon: "home", match: /\A#{Regexp.escape(dashboard_path)}\z/ },
      ({ label: "Counts", path: stock_counts_path, icon: "clipboard-check", match: section("counts"), badge: active_counts_badge } if can?("counts.perform") || can?("counts.manage") || can?("counts.approve")),
      { label: "Items", path: items_path, icon: "package", match: section("items") },
      { label: "Locations", path: locations_path, icon: "map-pin", match: section("locations", "sites") },
      ({ label: "Check-outs", path: checkouts_path, icon: "log-out", match: section("checkouts", "people"), badge: overdue_badge } if current_organization.feature?("checkouts")),
      ({ label: "Purchase orders", path: purchase_orders_path, icon: "cart", match: section("purchase_orders") } if current_organization.feature?("purchasing")),
      approvals_navigation,
      { label: "Activity", path: stock_transactions_path, icon: "history", match: section("activity") },
      # Businesses with frontline staff write stock off every day (ADR-033): waste, damage, loss.
      ({ label: current_organization.preset.write_off_profile[:label], path: waste_path, icon: "trash", match: /\A#{Regexp.escape(waste_path)}\z/ } if current_organization.crew_use_case? && can?("stock.adjust")),
      # Using stock on a job or a service (with its kits) and topping up vans (ADR-034),
      # where the business type's crew do those jobs.
      ({ label: current_organization.preset.use_profile[:label], path: usage_path, icon: CrewHelper::USE_ICONS.fetch(current_organization.preset.use), match: %r{/use\z|/kits} } if crew_job_in_use?("use") && can?("stock.adjust")),
      ({ label: "Restock vans", path: restock_path, icon: "refresh", match: %r{/restock\z} } if crew_job_in_use?("restock") && can?("stock.move")),
      ({ label: "Reports", path: reports_path, icon: "chart", match: section("reports", "exports") } if can?("reports.view"))
    ]
    nav.compact
  end

  # Crew screens (ADR-033): the day's jobs only. The sidebar, the More sheet
  # and the native More page all list these; the tab bars stay the same.
  def crew_navigation
    [
      { label: "Home", path: dashboard_path, icon: "home", match: /\A#{Regexp.escape(dashboard_path)}\z/ },
      ({ label: "Counts", path: stock_counts_path, icon: "clipboard-check", match: section("counts") } if %w[counts.perform counts.manage counts.approve].any? { |p| can?(p) }),
      *crew_jobs.reject { |job| %w[find count].include?(job.key) }.map { |job| { label: job.label, path: job.path, icon: job.icon, match: /\A#{Regexp.escape(job.path.split("?").first)}\z/ } },
      { label: "Items", path: items_path, icon: "package", match: section("items") },
      approvals_navigation
    ].compact
  end

  # A navigation entry's pages: the first path segments after the organization, so a report about locations
  # (/reports/locations) lights up Reports and not Locations too.
  def section(*names) = %r{\A#{Regexp.escape(request.script_name)}/(?:#{names.join("|")})(?:/|\z)}

  def overdue_badge = @overdue_badge ||= current_organization.checkouts.overdue.count

  def crew_job_in_use?(key) = Crew::Jobs.keys_for(current_organization).include?(key)

  # "Approvals" (with the waiting count) for people who can approve stock
  # changes; "My requests" for people whose changes wait for approval. The
  # count is only what this person can approve: not their own requests while
  # self-approval is off (ADR-074).
  def approvals_navigation
    requests = current_organization.adjustment_requests.pending
    if can?(Inventory::AdjustmentApproval::PERMISSION)
      waiting = @approvals_badge ||= current_organization.adjustment_requests.awaiting_approval_by(current_membership).count
      return unless current_organization.require_adjustment_approval || waiting.positive?
      { label: "Approvals", path: adjustment_requests_path, icon: "shield", match: %r{/adjustment_requests}, badge: waiting }
    elsif can?("stock.adjust")
      mine = @my_requests_badge ||= requests.where(requested_by: current_user).count
      return unless current_organization.require_adjustment_approval || mine.positive?
      { label: "My requests", path: adjustment_requests_path, icon: "shield", match: %r{/adjustment_requests}, badge: mine }
    end
  end

  def unread_notifications_count
    @unread_notifications_count ||= current_organization.notifications.where(user: current_user, read_at: nil).count
  end

  def active_counts_badge
    @active_counts_badge ||= current_organization.stock_counts.where(status: %w[in_progress in_review]).count
  end

  def nav_link_to(label, path, icon:, match: nil, badge: nil)
    current = match ? request.path.match?(match) : current_page?(path)
    link_to path, class: "nav-item", aria: { current: (current ? "page" : nil) } do
      safe_join([ icon(icon), tag.span(label, class: "flex-1"), (tag.span(badge, class: "badge-neutral") if badge.to_i.positive?) ].compact)
    end
  end

  def tab_link_to(label, path, icon:, match: nil, **opts)
    current = match ? request.path.match?(match) : current_page?(path)
    link_to path, class: "tab-item", aria: { current: (current ? "page" : nil) }, **opts do
      safe_join([ icon(icon, class: "size-6"), tag.span(label) ])
    end
  end

  # Page header: large title, optional subtitle/back link, actions on the right.
  # In the native apps the heading moves to the title bar (kept for VoiceOver)
  # and the back link gives way to the native back button. Pass native_title
  # when the heading isn't the title (Home's greeting stays on the page).
  def page_header(title, subtitle: nil, back: nil, native_title: nil, &actions)
    content_for(:title, title) unless content_for?(:title)
    @native_title ||= native_title || title
    render "shared/page_header", title:, subtitle:, back: (back unless native_app?), in_title_bar: native_title.nil?,
                                 actions: (actions ? capture(&actions) : nil)
  end

  def qty(value, item = nil, unit: true) = Quantity.format(value, item, unit:)

  # A long name shortened in the middle, for a one-line button: similar parts differ at the end (the size, the length,
  # the part number), so the end stays, and a bracketed part number stays whole ("Hydraulic hose assembly, -10…
  # (HY-1234)"). The counter's middleTrim (count_session_controller.js) does the same.
  def middle_trim(text, max = 40)
    text = text.to_s
    return text if text.length <= max
    code = text[/\s(\([^()]{1,14}\))\z/, 1]
    return "#{text[0, max - code.length - 2].rstrip}… #{code}" if code && code.length < max - 4
    tail = (max - 1) / 2
    "#{text[0, max - 1 - tail].rstrip}…#{text[-tail..].lstrip}"
  end

  # Rails lists only its own zone names. A zone saved from the browser at
  # sign-up ("America/Toronto") goes first, so it shows and stays selected
  # instead of the select falling back to the first zone in the list.
  def time_zone_priority(zone_name)
    zone = zone_name.presence && ActiveSupport::TimeZone[zone_name]
    zone && ActiveSupport::TimeZone.all.none? { |z| z.name == zone.name } ? [ zone ] : nil
  end

  # A location's full path ("Heavy Diesel Stores › Aisle 14 › Shelf C"):
  # shelf and bin names repeat across aisles. One query per request.
  def location_label(location) = location ? location_labels.full(location) : ""

  # The shortest end of its path that no other place shares: "Aisle 14 › Shelf C", or "Receiving" when there's one.
  # For messages and lists; where a place is chosen, the full path (location_options).
  def location_short_label(location) = location ? location_labels.short(location) : ""

  # [[full path, id], …] for a select of places, in the order given (Location.ordered: each place, then what's inside it).
  def location_options(locations) = locations.map { |location| [ location_label(location), location.id ] }

  def location_labels = @location_labels ||= Locations::Labels.new(current_organization)

  PLACE_GROUPS = { holding: "Where it is", recent: "Your recent places", other: "Other places" }.freeze

  # The options of a place picker for an item (Locations::Choices, ADR-075): where it is, each with how much
  # ("Stores › Aisle 01 › Shelf A · 36 ea"), then this person's recent places, then the rest, under headings when
  # there's more than one group. Each option says how much is there (data-available), for the live "Only 4 ea here"
  # (place_stock_controller.js). `holding_only` (Move's and Check out's From) is a short list, so a plain select, which
  # cuts off the end of a long name: each place goes by the end of its path no other place shares ("Aisle 01 › Shelf A
  # · 36 ea").
  def place_options(choices, selected, except: nil, holding_only: false)
    groups = choices.groups(except:, holding_only:).map do |key, places|
      [ PLACE_GROUPS.fetch(key), places.map { |place| place_option(choices, place, short: holding_only) } ]
    end
    selected = selected.id if selected.is_a?(Location)
    return options_for_select(groups.first&.last || [], selected) if groups.size <= 1
    grouped_options_for_select(groups, selected)
  end

  def place_option(choices, place, short: false)
    have = choices.quantity(place)
    name = short ? location_short_label(place) : location_label(place)
    text = choices.item && have.positive? ? "#{name} · #{qty(have, choices.item)}" : name
    [ text, place.id, { data: { available: Quantity.to_api(have) } } ]
  end

  # A quantity in a numeric (.num) table column: the number, then the unit in
  # a fixed-width slot, so the digits line up even when units differ
  # ("2 ea", "152.5 m", "26 box").
  def table_qty(value, item)
    number = Quantity.format(value, item, unit: false)
    value.nil? ? number : safe_join([ number, " ", tag.span(item.unit_label, class: "qty-unit") ])
  end

  # "5 units", "1 box", "2.5 kilograms" — counting units read as plain "units".
  def unit_word(item, quantity)
    name = item.unit&.name.to_s.downcase
    name = "unit" if name.blank? || name == "each"
    quantity.to_d == 1 ? name : name.pluralize
  end

  # A decimal as a form field shows it: "6", not "6.0"; "2.5", not "2.50".
  def plain_number(value)
    value.nil? ? nil : number_with_precision(value, precision: 4, strip_insignificant_zeros: true, delimiter: "")
  end

  def money(value, organization = current_organization)
    return "—" if value.nil?
    number_to_currency(value, unit: Money.symbol(organization&.currency || "USD"), precision: 2)
  end

  # An item's stock badge, by its Items::Health group (ADR-074) when the page looked it up (`group`), otherwise by its
  # own minimum. On order is calm, not red: "On the way" once every order for it has been sent (`orders`, its
  # Purchasing::OnOrder entries), "On order" while one is still a draft or waiting.
  def stock_badge(item, group: nil, orders: nil)
    state = group ? group.to_sym : item.stock_state
    return state_badge(state) unless state == :on_order
    orders.present? && orders.all?(&:placed?) ? tag.span("On the way", class: "badge-info") : tag.span("On order", class: "badge-info")
  end

  def state_badge(state)
    case state
    when :out then tag.span("Out of stock", class: "badge-danger")
    when :low then tag.span("Low stock", class: "badge-warning")
    when :on_order then tag.span("On order", class: "badge-info")
    when :not_stocked then tag.span("Out, not stocked", class: "badge-neutral", title: "None on hand and no minimum, so it isn't counted as at risk")
    end
  end

  # "3 days ago", or "in 7 days" for a time still to come (an invitation's expiry).
  def relative_time(time)
    return "—" unless time
    words = time.future? ? "in #{time_ago_in_words(time)}" : "#{time_ago_in_words(time)} ago"
    tag.time(words, datetime: time.iso8601, title: l(time, format: :long))
  end

  # What a role lets someone do, in the terms people ask about when inviting:
  # can they see the money, change items, approve counts, invite others.
  ROLE_POINTS = [
    [ "counts.perform", "count" ], [ "stock.adjust", "change stock" ], [ "items.manage", "add, edit and archive items" ],
    [ "stock.view_cost", "see costs and value" ], [ "counts.approve", "approve counts" ], [ "purchasing.manage", "order from vendors" ],
    [ "members.manage", "invite people" ], [ "settings.manage", "change settings" ]
  ].freeze

  def role_summary(role)
    can, cannot = ROLE_POINTS.partition { |permission, _| role.grants?(permission) }
    safe_join([ (tag.span("Can #{can.map(&:last).to_sentence}.", class: "block") if can.any?),
                (tag.span("Can't #{cannot.map(&:last).to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')}.", class: "block") if cannot.any?),
                (tag.span("Uses the simple crew screens.", class: "block") if role.crew_screens?) ].compact)
  end

  # A record's errors as sentences: "Enter your name. The passwords don't match." (config/locales/en.yml).
  def error_sentences(record)
    record.errors.full_messages.map { |message| message.end_with?(".", "?", "!") ? message : "#{message}." }.join(" ")
  end

  # magpie: the magpie in place of the icon, for the key empty states (direction D, ADR-056).
  def empty_state(title:, body: nil, icon: "inbox", magpie: false, &actions)
    render "shared/empty_state", title:, body:, icon_name: icon, magpie:, actions: (actions ? capture(&actions) : nil)
  end

  # Every data table goes in one of these. Wider than the screen, it scrolls
  # sideways with its identifying column (cells marked "pinned", after an
  # optional "pinned-lead" checkbox column) staying put. While it really
  # overflows, the table-scroll controller turns the moving headers pale and
  # shows the swipe hint on phones.
  #   card:  the box is a card of its own; false when the table sits inside one.
  #   inset: the hint lines up with a card's padding (the default without card:).
  #   note:  text that goes on the hint's line, before it (shown either way).
  def scroll_table(label:, hint: "Swipe the table left to see more columns.", card: true, inset: !card, note: nil, wrapper_class: nil, &block)
    hint_tag = tag.span(" #{hint}", class: "sm:hidden", hidden: true, data: { table_scroll_target: "hint" })
    spacing = inset ? "px-4 sm:px-5 pb-2" : "mb-2"
    line = if note
      tag.p(safe_join([ note, hint_tag ]), class: class_names("text-[13px] text-muted", spacing))
    else
      tag.p(hint_tag, class: class_names("text-[13px] text-muted sm:hidden", spacing), hidden: true, data: { table_scroll_target: "line" })
    end
    box = tag.div(capture(&block), class: class_names("relative overflow-x-auto", card: card), tabindex: 0, role: "region", aria: { label: },
                                   data: { table_scroll_target: "box" })
    tag.div(line + box, class: wrapper_class, data: { controller: "table-scroll" })
  end

  def field_error(record, attribute)
    return unless record.errors[attribute].any?
    tag.p(record.errors.full_messages_for(attribute).to_sentence, class: "field-error", id: "#{record.model_name.param_key}_#{attribute}_error")
  end

  def input_class(record, attribute, extra = nil)
    [ "input", ("input-error" if record.errors[attribute].any?), extra ].compact.join(" ")
  end
end
