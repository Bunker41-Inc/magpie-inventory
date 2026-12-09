require "test_helper"

# Fewer taps from Magpie's own data (ADR-080): Use and Damaged or lost start at this person's usual amount, check-out
# offers the people who borrow a tool most, items used together on jobs are offered as a kit, search puts what you use
# first, and a shop without purchase orders gets a shopping list.
class FewerTapsTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org(use_case: "auto_repair")
    @shop = create_location(@org, name: "Bay")
    @filter = create_item(@org, name: "Oil filter")
    @plug = create_item(@org, name: "Drain plug washer")
    @clerk = add_member(@org, nil, "owner") # stock put in by someone else, so it isn't this person's habit
    stock!(@filter, @shop, 100, actor: @clerk)
    stock!(@plug, @shop, 100, actor: @clerk)
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def use!(item, quantity, place: @shop, **params)
    post usage_path(org), params: { item_id: item.id, location_id: place.id, quantity: quantity.to_s, idempotency_key: SecureRandom.uuid, **params }
    assert_response :see_other
  end

  def waste!(item, quantity, reason: "damage")
    post waste_path(org), params: { item_id: item.id, location_id: @shop.id, quantity: quantity.to_s, reason:, idempotency_key: SecureRandom.uuid }
    assert_response :see_other
  end

  def amount_field = css_select("input#quantity").first["value"]

  # The ledger reads the database's clock (Inventory::Clock), which travel_to doesn't move.
  def at(time, &)
    clock = Inventory::Clock.method(:now)
    Inventory::Clock.define_singleton_method(:now) { time.in_time_zone }
    travel_to(time, &)
  ensure
    Inventory::Clock.define_singleton_method(:now, clock)
  end

  # ---- usual amounts ---------------------------------------------------------------------

  test "Use starts at this person's usual amount of the item, and says so quietly" do
    get usage_path(**org, item_id: @filter.id)
    assert_equal "1", amount_field
    assert_select "#use-quantity-usual", 0

    [ 2, 2, 1, 2, 3 ].each { |n| use!(@filter, n) }
    get usage_path(**org, item_id: @filter.id)
    assert_equal "2", amount_field
    assert_select "#use-quantity-usual", text: "Your usual: 2 ea"
    assert_select "input#quantity[aria-describedby~='use-quantity-usual']"

    get usage_path(**org, item_id: @plug.id)
    assert_equal "1", amount_field, "another item has its own usual"
    get usage_path(**org, item_id: @filter.id, quantity: "5")
    assert_equal "5", amount_field, "what the address or the form asks for wins"
    assert_select "#use-quantity-usual", 0
  end

  test "the usual is the most common of the last ten, the latest winning a tie" do
    [ 4, 4, 4, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 ].each { |n| use!(@filter, n) }
    assert_equal 1, StockHabits.new(@owner).usual_quantity(@filter, %w[usage]), "the 4s are older than the last ten"
    6.times { use!(@filter, 4) }
    assert_equal 4, StockHabits.new(@owner).usual_quantity(@filter, %w[usage]), "six 4s and four 1s"
    assert_equal 2, StockHabits.most_common([ 2, 3, 3, 2 ]), "a tie goes to the latest (first)"
    assert_nil StockHabits.new(@owner).usual_quantity(@plug, %w[usage])
  end

  test "only this person's own uses count, not a kit's lines and not one undone" do
    other = add_member(@org, nil, "owner")
    sign_in other.user
    3.times { use!(@filter, 6) }
    sign_in @user
    get usage_path(**org, item_id: @filter.id)
    assert_equal "1", amount_field, "someone else's"

    kit = @org.kits.create!(name: "Oil change", lines_attributes: [ { item_id: @filter.id, quantity: "4" } ])
    3.times { post usage_path(org), params: { kit_id: kit.id, idempotency_key: SecureRandom.uuid } }
    assert_equal 70, level(@filter, @shop).to_i, "the kit was used three times, after the other person's 18"
    get usage_path(**org, item_id: @filter.id)
    assert_equal "1", amount_field, "a kit keeps its own amounts and doesn't change the usual"

    use!(@filter, 2)
    use!(@filter, 2)
    use!(@filter, 9)
    post undo_path(org), params: { token: flash[:undo]["token"] }
    get usage_path(**org, item_id: @filter.id)
    assert_equal "2", amount_field, "the undone 9 doesn't count"
  end

  test "a request waiting for approval counts as the requester's" do
    crew = add_member(@org, nil, "member", locations: [ @shop ])
    @org.update!(require_adjustment_approval: true)
    sign_in crew.user
    2.times { use!(@filter, 3) }
    assert_equal 2, @org.adjustment_requests.where(status: "pending").count
    get usage_path(**org, item_id: @filter.id)
    assert_equal "3", amount_field
  end

  test "Damaged or lost starts at the usual write-off of the item; a lot past its date still starts at all of it" do
    2.times { waste!(@plug, 5) }
    waste!(@plug, 2, reason: "loss")
    use!(@plug, 1) # a use isn't a write-off
    get waste_path(**org, item_id: @plug.id)
    assert_equal "5", amount_field
    assert_select "#waste-quantity-usual", text: "Your usual: 5 ea"
    assert_select "form[data-place-stock-start-value='5']"

    get usage_path(**org, item_id: @plug.id)
    assert_equal "1", amount_field, "write-offs aren't uses"
  end

  test "the device's copy carries the usual amounts that aren't 1" do
    2.times { use!(@filter, 2) }
    use!(@plug, 1)
    2.times { waste!(@plug, 4) }
    get offline_catalog_path(org), as: :json
    person = response.parsed_body["person"]
    assert_equal({ @filter.id.to_s => "2" }, person["usual_use"])
    assert_equal({ @plug.id.to_s => "4" }, person["usual_waste"])
  end

  # ---- who's taking it -------------------------------------------------------------------

  # Signing in doesn't survive travelling in time (sessions time out), so an older check-out has its date moved instead.
  def check_out!(item, holder, at: nil)
    post checkouts_path(org.merge(item_id: item.id)), params: { idempotency_key: SecureRandom.uuid, holder:, location_id: @shop.id, checkout: { quantity: "1" } }
    assert_response :redirect
    @org.checkouts.order(:id).last.tap { |checkout| checkout.update_columns(checked_out_at: at) if at }
  end

  test "Check out offers the people who borrow the tool most, and chooses nobody until someone is" do
    @org.update!(features: @org.features | %w[checkouts])
    drill = create_item(@org, name: "Drill", item_type: "equipment")
    stock!(drill, @shop, 20, actor: @clerk)
    sam, mei, luc, ana = %w[Sam Mei Luc Ana].map { |name| @org.people.create!(name:) }
    tech = add_member(@org, create_user(name: "Tara Tech"), "member")
    [ [ sam, 3 ], [ mei, 1 ], [ luc, 2 ], [ ana, 1 ] ].each { |person, times| times.times { check_out!(drill, "person:#{person.id}") } }
    2.times { check_out!(drill, "user:#{tech.user_id}") }
    3.times { check_out!(drill, "user:#{@user.id}") } # the person checking out: not offered
    check_out!(drill, "person:#{ana.id}", at: 1.minute.from_now) # as many as Luc and Tara, and the latest
    undone = check_out!(drill, "person:#{mei.id}")
    undone.update!(status: "undone")
    check_out!(drill, "person:#{mei.id}", at: (Checkouts::UsualHolders::DAYS + 1).days.ago) # too long ago to count

    get new_checkout_path(**org, item_id: drill.id)
    assert_select "[role=group][aria-labelledby=usual-holders] button[data-action='holder#choose']" do |buttons|
      assert_equal [ "Sam", "Ana", "Tara Tech" ], buttons.map { |b| b.text.strip }, "most often first, then the latest; Mei's undone and old ones don't count"
      assert_equal [ "person:#{sam.id}", "person:#{ana.id}", "user:#{tech.user_id}" ], buttons.map { |b| b["data-holder-key-param"] }
      assert(buttons.all? { |b| b["aria-pressed"] == "false" })
    end
    assert_select "select#holder option[selected]", 0, "nobody chosen, not even the person checking out"
    assert_select "select#holder option[value='']", text: "Choose who"
    assert_select "form[data-holder-me-value='user:#{@user.id}']"
    assert_select "p#holder-is-you[hidden]", text: /That's you/

    sam.update!(archived_at: Time.current)
    get new_checkout_path(**org, item_id: drill.id)
    assert_equal [ "Ana", "Tara Tech", "Luc" ], css_select("[aria-labelledby=usual-holders] button").map { |b| b.text.strip }, "archived people aren't offered"

    post checkouts_path(org.merge(item_id: drill.id)), params: { idempotency_key: SecureRandom.uuid, location_id: @shop.id, checkout: { quantity: "1" } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Choose who it's going to/

    post checkouts_path(org.merge(item_id: drill.id)), params: { idempotency_key: SecureRandom.uuid, holder: "user:#{@user.id}", location_id: @shop.id, checkout: { quantity: "0" } }
    assert_select "p#holder-is-you:not([hidden])", text: "That's you. If someone else is taking it, choose them instead."

    get new_checkout_path(**org, item_id: @plug.id)
    assert_select "[aria-labelledby=usual-holders]", 0, "never checked out: nothing to offer"
  end

  test "the check-out screen kept for offline use carries who usually takes each tool, and who's checking out" do
    @org.update!(features: @org.features | %w[checkouts])
    drill = create_item(@org, name: "Drill", item_type: "equipment")
    stock!(drill, @shop, 5, actor: @clerk)
    sam = @org.people.create!(name: "Sam")
    2.times { check_out!(drill, "person:#{sam.id}") }
    check_out!(drill, "user:#{@user.id}")

    get new_checkout_path(org)
    config = JSON.parse(css_select("[data-controller=offline-view]").first["data-offline-view-config-value"])
    assert_equal({ drill.id.to_s => [ "person:#{sam.id}" ] }, config["usual_holders"])
    assert_equal "user:#{@user.id}", config["me"]
  end

  # ---- make a kit? -----------------------------------------------------------------------

  # Three oil changes: a filter, a washer and 5 L of oil each time; a fourth job took a filter and wipers.
  def oil_changes(jobs = %w[RO-1 RO-2 RO-3])
    @oil = create_item(@org, name: "Engine oil 5W-30", unit: @org.units.find_by(abbreviation: "L") || @org.units.create!(name: "Litre", abbreviation: "L"))
    @wipers = create_item(@org, name: "Wiper blades")
    stock!(@oil, @shop, 100, actor: @clerk)
    stock!(@wipers, @shop, 100, actor: @clerk)
    jobs.each do |job|
      use!(@filter, 1, job_reference: job)
      use!(@plug, 1, job_reference: job.downcase) # the same job, typed in lower case
      use!(@oil, job == jobs.last ? 4 : 5, job_reference: job)
    end
    use!(@filter, 1, job_reference: "RO-9")
    use!(@wipers, 2, job_reference: "RO-9")
  end

  test "items often used on the same job are offered as a kit on the Kits page, with their usual amounts" do
    oil_changes
    get kits_path(org)
    assert_select "[data-kit-suggestion]", 1
    assert_select "[data-kit-suggestion='#{[ @filter, @plug, @oil ].map(&:id).sort.join('-')}']" do
      assert_select "h2", text: "These 3 often go on the same job — make a kit?"
      assert_equal [ "1 ea Oil filter", "1 ea Drain plug washer", "5 L Engine oil 5W-30" ].sort, css_select("li").map { |li| li.text.squish }.sort
      assert_select "p", text: "Used together on 3 jobs in the last 90 days."
      assert_select "a[href=?]", new_kit_path(**org, suggestion: [ @filter, @plug, @oil ].map(&:id).sort.join("-")), text: "Make a kit"
      assert_select "form[action=?] button", kit_suggestion_dismissals_path(org), text: "Not a kit"
    end
  end

  test "Make a kit opens the kit filled in to look over and save, and then it isn't offered again" do
    oil_changes
    key = [ @filter, @plug, @oil ].map(&:id).sort.join("-")
    get new_kit_path(**org, suggestion: key)
    name = css_select("input#kit_name").first["value"]
    assert_equal "Drain plug washer, Engine oil 5W-30 and Oil filter", name, "the names in order (sorted here, not by the database)"
    lines = css_select("[data-nested-rows-target=container] [data-nested-row]").map { |row| [ row.at_css("input[name$='[item_id]']")&.[]("value").to_i, row.at_css("input[name$='[quantity]']")["value"] ] }
    assert_equal [ [ @filter.id, "1" ], [ @plug.id, "1" ], [ @oil.id, "5" ] ].sort, lines.sort

    post kits_path(org), params: { kit: { name:, lines_attributes: lines.each_with_index.to_h { |(id, amount), i| [ i.to_s, { item_id: id, quantity: amount } ] } } }
    assert_redirected_to kits_path(org)
    kit = @org.kits.find_by!(name:)
    assert_equal({ @filter.id => 1, @plug.id => 1, @oil.id => 5 }, kit.lines.to_h { |l| [ l.item_id, l.quantity.to_i ] })
    get kits_path(org)
    assert_select "[data-kit-suggestion]", 0, "a kit has them now"

    get new_kit_path(**org, suggestion: "#{@filter.id}-#{@wipers.id}")
    assert_select "input#kit_name:not([value])", 1, "not a suggestion: an empty form"
  end

  test "Not a kit is remembered for everyone, and for any few of those items" do
    oil_changes
    key = [ @filter, @plug, @oil ].map(&:id).sort.join("-")
    post kit_suggestion_dismissals_path(org), params: { items: key, return_to: "kits" }
    assert_redirected_to kits_path(org)
    assert_equal [ [ @filter, @plug, @oil ].map(&:id).sort ], @org.kit_suggestion_dismissals.pluck(:item_ids)
    post kit_suggestion_dismissals_path(org), params: { items: key }
    assert_equal 1, @org.kit_suggestion_dismissals.count, "once"
    sign_in add_member(@org, nil, "owner").user
    get kits_path(org)
    assert_select "[data-kit-suggestion]", 0
    assert_empty Kits::Suggestions.new(@org).call

    other, = setup_org
    post kit_suggestion_dismissals_path(org), params: { items: "#{create_item(other).id}-#{create_item(other).id}" }
    assert_equal 1, @org.kit_suggestion_dismissals.count, "another organization's items"
  end

  test "using one of them on a job offers the kit on the next screen, to people who set up kits" do
    oil_changes
    use!(@oil, 5, job_reference: "RO-10")
    follow_redirect!
    assert_select "[data-kit-suggestion]", 1
    assert_select "[data-kit-suggestion] form input[name=return_to][value=use]"
    get usage_path(org)
    assert_select "[data-kit-suggestion]", 0, "only right after"

    use!(@wipers, 1, job_reference: "RO-10")
    follow_redirect!
    assert_select "[data-kit-suggestion]", 0, "wipers aren't part of one"
    use!(@oil, 5, job_reference: "")
    follow_redirect!
    assert_select "[data-kit-suggestion]", 0, "not on a job (the reference cleared)"

    crew = add_member(@org, nil, "crew", locations: [ @shop ])
    sign_in crew.user
    use!(@oil, 5, job_reference: "RO-11")
    follow_redirect!
    assert_select "[data-kit-suggestion]", 0, "crew don't set up kits"
  end

  test "fewer than three jobs, different days and undone uses don't make a kit" do
    oil_changes(%w[RO-1 RO-2])
    assert_empty Kits::Suggestions.new(@org).call, "two jobs"

    at(1.day.from_now) do
      post_stock(@org, @owner, [ ledger_line(@filter, @shop, -1, "usage"), ledger_line(@plug, @shop, -1, "usage") ], job_reference: "RO-1")
      assert_equal 1, Kits::Suggestions.new(@org).call.size, "RO-1 on another day is another job"
    end

    use!(@filter, 1, job_reference: "RO-3")
    use!(@plug, 1, job_reference: "RO-3")
    use!(@oil, 5, job_reference: "RO-3")
    assert_equal 3, Kits::Suggestions.new(@org).call.first.size
    post undo_path(org), params: { token: flash[:undo]["token"] }
    assert_equal [ @filter, @plug ].map(&:id).sort, Kits::Suggestions.new(@org).call.first.item_ids, "the oil on RO-3 was undone"
  end

  # ---- the shopping list -----------------------------------------------------------------

  # A café without purchase orders: milk and oat milk from the cash-and-carry, beans from the roaster for the counter,
  # sugar from nowhere in particular, and napkins with plenty.
  def cafe
    @org.update!(use_case: "cafe", features: @org.features - %w[purchasing])
    costco, roaster = %w[Costco Roaster].map { |name| @org.vendors.create!(name:) }
    @counter = create_location(@org, name: "Front counter")
    @milk = create_item(@org, name: "Milk 2L", vendor: costco, min_quantity: 6, reorder_quantity: 12)
    @oat = create_item(@org, name: "Oat milk", vendor: costco, min_quantity: 4)
    @beans = create_item(@org, name: "Espresso beans", vendor: roaster)
    @sugar = create_item(@org, name: "Sugar", min_quantity: 2)
    @napkins = create_item(@org, name: "Napkins", min_quantity: 10)
    stock!(@milk, @shop, 2, actor: @clerk)
    stock!(@beans, @shop, 9, actor: @clerk)
    stock!(@beans, @counter, 1, actor: @clerk)
    @beans.reorder_levels.create!(organization: @org, location: @counter, min_quantity: 3)
    stock!(@sugar, @counter, 2, actor: @clerk)
    stock!(@napkins, @shop, 50, actor: @clerk)
  end

  def line_texts = css_select("section[aria-labelledby^=shop-]").map { |s| [ s.at_css("h2").text.squish, s.css("li label").map { |l| l.text.squish } ] }

  test "the shopping list has what's low or out, how much to buy, by store" do
    cafe
    get shopping_list_path(org)
    assert_response :success
    assert_equal [
      [ "Costco · 2 items", [ "Milk 2L 2 ea left · minimum 6 ea · goes to Bay", "Oat milk None left · minimum 4 ea · goes to Bay" ] ],
      [ "Roaster · 1 item", [ "Espresso beans 1 ea left · minimum 3 ea · for Front counter" ] ],
      [ "No store set · 1 item", [ "Sugar 2 ea left · minimum 2 ea · goes to Front counter" ] ]
    ], line_texts
    amounts = css_select("input[name^='quantities']").to_h { |i| [ i["name"], i["value"] ] }
    assert_equal({ "quantities[#{@milk.id}-]" => "12", "quantities[#{@oat.id}-]" => "5", "quantities[#{@beans.id}-#{@counter.id}]" => "3",
                   "quantities[#{@sugar.id}-]" => "1" }, amounts, "Usually reorder, else enough to be back above the minimum (at it is still low)")
    assert_select "li", text: /Napkins/, count: 0
    assert_select "input[name='places[#{@milk.id}-]'][value='#{@shop.id}']"
    assert_select "input[name='places[#{@beans.id}-#{@counter.id}]'][value='#{@counter.id}']"
    assert_select "form[data-controller=shopping-list][data-shopping-list-key-value='magpie.shopping:#{@user.id}:#{@org.slug}']"
    assert_select "button[data-action='print#print']", text: /Print/
    assert_select "button[type=submit]", text: "Add what I bought"
  end

  test "in the app, Print goes to the system print sheet, and stays hidden until the app says it can print" do
    cafe
    get shopping_list_path(org), headers: { "User-Agent" => "Magpie iOS/2.1.0; Hotwire Native iOS; Turbo Native iOS; bridge-components: [print]" }
    assert_select "button[hidden][data-controller='bridge--print'][data-action='bridge--print#print']", text: /Print/
    assert_select "button[data-action='print#print']", count: 0, message: "window.print() does nothing in the app's web view"
  end

  test "Add what I bought records each ticked line as received where it goes, in one go, with Undo" do
    cafe
    get shopping_list_path(org)
    post shopping_list_path(org), params: { idempotency_key: SecureRandom.uuid, bought: [ "#{@milk.id}-", "#{@beans.id}-#{@counter.id}" ],
                                            quantities: { "#{@milk.id}-" => "10", "#{@beans.id}-#{@counter.id}" => "3", "#{@oat.id}-" => "4" },
                                            places: { "#{@milk.id}-" => @shop.id, "#{@beans.id}-#{@counter.id}" => @counter.id, "#{@oat.id}-" => @shop.id } }
    assert_redirected_to shopping_list_path(org)
    assert_equal "Added 10 ea Milk 2L and 3 ea Espresso beans.", flash[:notice]
    assert_equal [ @milk.id, @beans.id ].sort, flash[:undo]["items"].sort
    assert_equal 12, level(@milk, @shop)
    assert_equal 4, level(@beans, @counter)
    assert_equal 0, level(@oat, @shop), "not ticked"
    received = StockMovement.where(organization: @org, reason: "receipt").includes(:stock_transaction)
    assert_equal 2, received.map(&:stock_transaction_id).uniq.size, "one stock change per item"
    assert(received.all? { |m| m.stock_transaction.note == "Shopping list" })

    follow_redirect!
    assert_select "form[data-shopping-list-clear-value=true]", 1, "the device forgets the ticks"
    assert_select ".toast form[action=?] button", undo_path(org), text: "Undo"
    assert_equal [ "Costco · 1 item", "No store set · 1 item" ], line_texts.map(&:first), "milk and the counter's beans are fine now"

    post undo_path(org), params: { token: flash[:undo]["token"], return_to: "/o/#{@org.slug}/shopping-list" }
    assert_equal 2, level(@milk, @shop)
    assert_equal 1, level(@beans, @counter)
  end

  test "nothing is added when a line has a problem, and the form keeps what was ticked" do
    cafe
    @oat.update!(track_lots: true)
    post shopping_list_path(org), params: { idempotency_key: SecureRandom.uuid, bought: [ "#{@milk.id}-", "#{@oat.id}-" ],
                                            quantities: { "#{@milk.id}-" => "12", "#{@oat.id}-" => "4" }, places: { "#{@milk.id}-" => @shop.id, "#{@oat.id}-" => @shop.id } }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Nothing was added.*Oat milk: enter the lot number[.]/m
    assert_select "input[type=checkbox][value='#{@milk.id}-'][checked]"
    assert_equal 2, level(@milk, @shop), "all or nothing"

    post shopping_list_path(org), params: { idempotency_key: SecureRandom.uuid }
    assert_select "[role=alert]", text: /Tick what you bought first/

    post shopping_list_path(org), params: { idempotency_key: SecureRandom.uuid, bought: [ "#{@milk.id}-", "#{@oat.id}-" ],
                                            quantities: { "#{@milk.id}-" => "12", "#{@oat.id}-" => "4" }, lot_numbers: { "#{@oat.id}-" => "L-77" },
                                            places: { "#{@milk.id}-" => @shop.id, "#{@oat.id}-" => @shop.id } }
    assert_redirected_to shopping_list_path(org)
    assert_equal 4, level(@oat, @shop, lot: @oat.lots.sole)
    assert_equal "L-77", @oat.lots.sole.number
  end

  test "without Usually reorder, the shopping list buys about 4 weeks' use when it's used often enough to tell" do
    cafe
    UsageRate.create!(organization: @org, item: @oat, daily_rate: 0.5, used: 30, uses: 20, history_days: 60, computed_at: Time.current)
    get shopping_list_path(org)
    amounts = css_select("input[name^='quantities']").to_h { |i| [ i["name"], i["value"] ] }
    assert_equal "14", amounts["quantities[#{@oat.id}-]"], "28 days at half a day, as What to reorder suggests (ADR-078)"
    assert_equal "12", amounts["quantities[#{@milk.id}-]"], "Usually reorder still decides"
    assert_equal "1", amounts["quantities[#{@sugar.id}-]"], "not enough history: back above the minimum"
  end

  test "Home's low row leads to the shopping list without purchase orders, and to What to reorder with them" do
    cafe
    get dashboard_path(org)
    assert_select "a[href=?]", shopping_list_path(org), text: /Shopping list/
    assert_select "a[href=?]", reorder_suggestions_path(org), 0

    @org.update!(features: @org.features | %w[purchasing])
    get dashboard_path(org)
    assert_select "a[href=?]", reorder_suggestions_path(org), text: /Order what's low/
    assert_select "a[href=?]", shopping_list_path(org), 0
    get shopping_list_path(org)
    assert_select "h2", text: "You order from vendors here"
    assert_select "a[href=?]", reorder_suggestions_path(org), text: "What to reorder"
    assert_select "form[data-controller=shopping-list]", 0
  end

  test "someone who can't change stock doesn't get the shopping list" do
    cafe
    viewer = add_member(@org, nil, "viewer")
    sign_in viewer.user
    get shopping_list_path(org)
    assert_response :forbidden
  end
end
