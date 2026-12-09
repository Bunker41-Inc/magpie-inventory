require "test_helper"

# Items and places whose counts are often off what was expected, flagged where counts are planned and reviewed, with
# ways to count them more often (Counts::OftenOff, ADR-079).
class OftenOffTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.parse("2026-12-08 17:00 UTC")
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
    @bin = create_location(@org, name: "Bin")
    @filter = create_item(@org, name: "Filter", cost: "4.00")
    @tape = create_item(@org, name: "Tape", cost: "1.00")
    stock!(@filter, @shelf, 10, actor: @owner)
    stock!(@tape, @shelf, 10, actor: @owner)
  end

  def org = { script_name: "/o/#{@org.slug}" }

  # A count of these items, each counted at its expected quantity plus the difference given, differences adjusted
  # (or kept, so the record was right), completed a day after the last.
  def complete_count(diffs, keep: [], location_ids: nil)
    travel 1.day
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "items", item_ids: diffs.keys.map(&:id), location_ids:)
    assert form.save, form.errors.full_messages.to_sentence
    count = form.count
    count.lines.includes(:item).find_each do |line|
      counted = line.expected_quantity + diffs.fetch(line.item)
      Counts::RecordEntry.call(count:, actor: @owner, client_uuid: SecureRandom.uuid, line:, quantity: counted.to_s, mode: "set")
    end
    Counts::Workflow.submit!(count:, actor: @owner)
    count.lines.reload.each do |line|
      next if diffs.fetch(line.item).zero?
      Counts::Workflow.resolve!(count:, actor: @owner, line:, resolution: keep.include?(line.item) ? "keep" : "adjust", note: "Checked")
    end
    Counts::Complete.call(count: count.reload, actor: @owner, uncounted_policy: "keep")
    count.reload
  end

  def flags = Counts::OftenOff.new(@org).items

  test "each counted line keeps its difference when the count is completed" do
    count = complete_count({ @filter => -3, @tape => 0 })
    assert_equal({ "Filter" => BigDecimal("-3"), "Tape" => BigDecimal("0") }, count.lines.includes(:item).to_h { [ _1.item.name, _1.variance ] })
  end

  test "an item off in 3 of its last 4 counts is flagged; 2 small ones aren't; the record kept right doesn't count" do
    complete_count({ @filter => -1, @tape => 1 })
    complete_count({ @filter => 0, @tape => 1 }, keep: [ @tape ]) # the count was wrong, not the record
    complete_count({ @filter => -2, @tape => 0 })
    assert_empty flags
    complete_count({ @filter => 1, @tape => -1 })
    flag = flags.sole
    assert_equal [ @filter, 4, 3 ], [ flag.item, flag.counts, flag.off ]
    assert_equal "Often off: 3 of the last 4 counts", flag.label
    assert_equal BigDecimal("16"), flag.drift, "4 units off at $4.00"

    complete_count({ @filter => 0, @tape => 0 })
    complete_count({ @filter => 0, @tape => 0 })
    assert_empty flags, "only the last 4 counts: now 1 of them was off"
  end

  test "two counts off by a lot of money are enough" do
    pump = create_item(@org, name: "Pump", cost: "150.00")
    stock!(pump, @shelf, 5, actor: @owner)
    complete_count({ pump => -1 })
    complete_count({ pump => 0 })
    assert_empty flags, "$150 off once"
    complete_count({ pump => 1 })
    assert_equal [ [ pump, 2, BigDecimal("300") ] ], flags.map { [ _1.item, _1.off, _1.drift ] }
  end

  test "counts more than a year old don't count" do
    2.times { complete_count({ @filter => -1 }) }
    travel 400.days
    2.times { complete_count({ @filter => -1 }) }
    assert_empty flags
    complete_count({ @filter => -1 })
    assert_equal [ 3 ], flags.map(&:off)
  end

  test "a place where a third of the lines counted are off is flagged" do
    items = 6.times.map { |i| create_item(@org, name: "Part #{i}").tap { stock!(_1, @bin, 5, actor: @owner) } }
    complete_count(items.to_h { [ _1, 0 ] }.merge(items[0] => 1, items[1] => -1), location_ids: [ @bin.id ])
    assert_empty Counts::OftenOff.new(@org).places, "2 off: fewer than 3"
    complete_count(items.to_h { [ _1, 0 ] }.merge(items[2] => 1), location_ids: [ @bin.id ])
    assert_empty Counts::OftenOff.new(@org).places, "3 of 12 lines: under a third"
    complete_count(items.to_h { [ _1, 0 ] }.merge(items[3] => 1, items[4] => 1, items[5] => 1), location_ids: [ @bin.id ])
    place = Counts::OftenOff.new(@org).places.sole
    assert_equal [ @bin, 18, 6 ], [ place.location, place.lines, place.off ]

    restricted = add_member(@org, nil, "manager", locations: [ @shelf ])
    assert_empty Counts::OftenOff.new(@org).places(membership: restricted), "only places they can see"
  end

  test "the item page, Counts and the review flag it, and offer to count it more often" do
    3.times { complete_count({ @filter => -1, @tape => 0 }) }
    count = complete_count({ @filter => 1, @tape => 0 })
    sign_in @user

    get item_path(@filter, **org)
    assert_select "#often-off" do
      assert_select ".badge-warning", text: "Often off: 4 of the last 4 counts"
      assert_select "a[href=?]", new_stock_count_path(scope_kind: "items", item_ids: [ @filter.id ], **org), text: "Count it again"
    end
    get item_path(@tape, **org)
    assert_select "#often-off", count: 0

    get stock_counts_path(org)
    assert_select "#often-off" do
      assert_select "a", text: /Filter.*4 of the last 4 counts/m
      assert_select "form[action=?] button", stock_counts_path(**org), text: /Spot check it now/
      assert_select "form[action=?] button", often_off_count_templates_path(**org), text: /Count it every week/
    end

    get review_stock_count_path(count, **org, filter: "all")
    assert_select "p", text: "Often off in its last counts", count: 1
  end

  test "a spot check starts a count of just those items, blind when crew count" do
    3.times { complete_count({ @filter => -1, @tape => 0 }) }
    add_member(@org, nil, "crew")
    sign_in @user
    get stock_counts_path(org)
    form = css_select("#often-off form[action='#{stock_counts_path(**org)}']").sole
    params = form.css("input[type=hidden]").to_h { [ _1["name"], _1["value"] ] }.except("authenticity_token")
    assert_equal({ "stock_count[scope_kind]" => "items", "stock_count[item_ids][]" => @filter.id.to_s, "stock_count[name]" => "Spot check: often off",
                   "stock_count[blind]" => "1", "stock_count[start_now]" => "1" }, params)
    post stock_counts_path(org), params: { stock_count: { scope_kind: "items", item_ids: [ @filter.id ], name: "Spot check: often off", blind: "1", start_now: "1" } }
    spot = @org.stock_counts.order(:id).last
    assert_equal [ "Spot check: often off", [ @filter.id ], true, "in_progress" ], [ spot.name, spot.scope_item_ids, spot.blind, spot.status ]
  end

  test "Count them every week makes one weekly schedule of those items, adds to it after, and editing it keeps them" do
    sign_in @user
    post often_off_count_templates_path(org), params: { item_ids: [ @filter.id ] }
    template = @org.count_templates.sole
    assert_equal [ "Often off", "weekly", 1, [ @filter.id ], "partial", Date.current + 1 ],
                 [ template.name, template.frequency, template.interval, template.scope_item_ids, template.count_type, template.next_run_on ]
    assert_equal "1 item added to Often off: counted every week, next on #{(Date.current + 1).to_fs(:long)}.", flash[:notice]

    post often_off_count_templates_path(org), params: { item_ids: [ @filter.id, @tape.id ] }
    assert_equal [ @filter.id, @tape.id ], template.reload.scope_item_ids
    assert_equal 1, @org.count_templates.count

    get edit_count_template_path(template, **org)
    assert_select "#template-items", text: /2 chosen items, added because their counts are often off/
    patch count_template_path(template, **org), params: { count_template: { name: "Often off", frequency: "weekly", interval: "1", next_run_on: template.next_run_on, location_ids: [ @shelf.id ] } }
    assert_equal({ "item_ids" => [ @filter.id, @tape.id ], "often_off" => true, "location_ids" => [ @shelf.id ] }, template.reload.scope.slice("item_ids", "often_off", "location_ids"))

    travel 1.day
    count = Counts::FromTemplate.call(template.reload)
    assert_equal [ @filter.id, @tape.id ].sort, count.lines.distinct.pluck(:item_id).sort
  end

  test "blind counts stay blind: counters see neither the flag on the review nor what was expected" do
    3.times { complete_count({ @filter => -1, @tape => 0 }) }
    form = Counts::Create.new(organization: @org, actor: @owner, scope_kind: "items", item_ids: [ @filter.id ], blind: true)
    assert form.save
    blind = form.count
    counter = add_member(@org, nil, "member")
    blind.assignments.create!(organization: @org, user: counter.user)
    line = blind.lines.sole
    Counts::RecordEntry.call(count: blind, actor: counter, client_uuid: SecureRandom.uuid, line:, quantity: "9", mode: "set")
    Counts::Workflow.submit!(count: blind, actor: counter)

    sign_in counter.user
    get review_stock_count_path(blind, **org, filter: "all")
    assert_response :success
    assert_no_match "Often off", response.body
    get stock_counts_path(org)
    assert_select "#often-off", count: 0, text: nil

    sign_in @user
    get review_stock_count_path(blind, **org, filter: "all")
    assert_match "Often off in its last counts", response.body
  end
end
