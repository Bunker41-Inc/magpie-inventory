require "test_helper"

# Counting one item at a time, the finish screen, and finishing a count with no connection (design direction D,
# ADR-056 and ADR-057).
class CountFinishTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    @shop = create_location(@org, name: "Shop")
    @gloves = create_item(@org, name: "Gloves")
    @tape = create_item(@org, name: "Tape")
    stock!(@gloves, @shop, 10, actor: @owner)
    stock!(@tape, @shop, 4, actor: @owner)
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def start_count(blind: false)
    Counts::Create.new(organization: @org, actor: @owner, name: "Shop", scope_kind: "everything", blind:).tap(&:save).count
  end

  def count!(count, membership, item, quantity, at: nil)
    Counts::RecordEntry.call(count:, actor: membership, client_uuid: SecureRandom.uuid, line: count.lines.find_by!(item:), quantity: quantity.to_s, mode: "set",
                             source: (at ? "offline" : "manual"), recorded_at: at&.iso8601)
  end

  def offline(mutations) = post("/o/#{@org.slug}/offline/mutations", params: { mutations:, sent_at: Time.current.iso8601 }, as: :json)

  test "the count page carries one item at a time for the people counting, and only for them" do
    count = start_count
    sign_in @user
    get stock_count_path(count, **org)
    assert_select "[data-count-session-target=modeBar][hidden] button[data-mode=tally]", "One at a time"
    assert_select "[data-count-session-target=modeBar] button[data-mode=list]", "List"
    template = css_select("template[data-count-session-target=tallyTemplate]").first
    assert template, "the tally's markup, filled in on the device"
    assert_includes template.inner_html, 'aria-label="Type a number"'
    assert_includes template.inner_html, "None here"
    assert_includes template.inner_html, "Done counting"
  end

  test "the finish screen: what this person counted, how long it took, and the differences in plain words" do
    count = start_count
    # Entries take the database's clock (Inventory::Clock): ten minutes from the first to the last.
    count.update_columns(started_at: 30.minutes.ago)
    now = Time.current # one clock for both: the first entry's save can cross a second, and times are sent to the second
    count!(count, @owner, @gloves, 8, at: now - 12.minutes) # recorded on a device, ten minutes apart
    count!(count, @owner, @tape, 4, at: now - 2.minutes)
    sign_in @user
    post submit_stock_count_path(count, **org)
    follow_redirect!
    assert_select "h1", "Counting finished"
    assert_select ".label-tape", text: /Nice work/
    assert_match "You counted 2 items in 10 min.", response.body
    assert_select ".receipt dd", text: "10 min"
    assert_select "section[aria-labelledby=differences-heading] li", 1
    assert_select "li", text: /Gloves.*counted 8.*expected 10/m
    assert_select "li span", text: /2\s+fewer/
    assert_select "a[href=?]", review_stock_count_path(count, **org), text: /Check the differences/
  end

  test "the receipt's numbers agree: differences in what this person counted, others' below; hours read as hours" do
    count = start_count
    colleague = create_user
    membership = add_member(@org, colleague, "manager")
    count.update_columns(started_at: 4.hours.ago)
    # Whole seconds, as an offline entry's time is sent: two calls to "ago" can fall either side of a second, and the
    # receipt rounds up, so 219 minutes and a second would read "3 h 40 min".
    now = Time.current.change(usec: 0)
    count!(count, @owner, @gloves, 8, at: now - 220.minutes)
    count!(count, @owner, @gloves, 7, at: now - 1.minute)
    count!(count, membership, @tape, 1)
    sign_in @user
    post submit_stock_count_path(count, **org)
    follow_redirect!
    assert_select ".receipt dt", text: "You counted"
    assert_select ".receipt dd", text: "1 item"
    assert_select ".receipt dd", text: "3 h 39 min"
    assert_select ".receipt dt", text: "Didn't match"
    assert_select ".receipt dd", text: "1"
    assert_select "section[aria-labelledby=differences-heading] li", 1
    assert_select "li", text: /Gloves.*counted 7.*expected 10/m
    assert_select "li", text: /Tape/, count: 0
    assert_select "p", text: "1 more difference in what others counted, on the full list."
    assert_match "You counted 1 item in 3 h 39 min.", response.body
  end

  test "a blind count far from what was expected is flagged for the reviewer, never shown to the counter" do
    count = start_count(blind: true)
    member = create_user
    membership = add_member(@org, member, "member")
    count!(count, membership, @gloves, 31)
    count!(count, membership, @tape, 3)
    sign_in member
    get review_stock_count_path(count, **org)
    assert_no_match(/A lot more|worth a recount/, response.body)
    get stock_count_path(count, **org)
    assert_no_match(/A lot more|worth a recount/, response.body)

    sign_in @user
    get review_stock_count_path(count, **org)
    assert_select "p", text: "A lot more than expected: worth a recount", count: 1
    assert_equal [ :more, :fewer, nil, nil, nil, :more ], [ [ 31, 10 ], [ 1, 9 ], [ 6, 2 ], [ 12, 5 ], [ nil, 2 ], [ 5, 0 ] ].map { |c, e| Counts::FarOff.call(c, e) }
  end

  test "a long count's time: minutes, whole hours, hours and minutes" do
    helper = Object.new.extend(StockCountsHelper)
    assert_equal [ "1 min", "59 min", "1 h", "3 h 40 min", "26 h 5 min" ], [ 1, 59, 60, 220, 1565 ].map { |m| helper.duration_words(m) }
  end

  test "a blind count's counter sees what they did, but not the differences" do
    count = start_count(blind: true)
    member = create_user
    membership = add_member(@org, member, "member")
    count!(count, membership, @gloves, 8)
    sign_in member
    post submit_stock_count_path(count, **org)
    follow_redirect!
    assert_select "h1", "Sent for review"
    assert_match "You counted 1 item", response.body
    assert_select "#differences-heading", count: 0
    assert_no_match(/expected/, response.body)
    assert_no_match(/fewer/, response.body)
  end

  test "the finish screen waits until counting has finished" do
    count = start_count
    sign_in @user
    get finished_stock_count_path(count, **org)
    assert_redirected_to stock_count_path(count, **org)
  end

  test "finishing offline: count.submit closes the count once, from the web outbox or the native queue alike" do
    count = start_count
    sign_in @user
    entry = { id: "e1", type: "count_entry.create", payload: { count_id: count.id, line_id: count.lines.find_by!(item: @gloves).id, quantity: "9", mode: "set" } }
    submit = { id: "s1", type: "count.submit", payload: { count_id: count.id } }
    offline([ entry, submit ])
    results = response.parsed_body["results"].index_by { |r| r["id"] }
    assert_equal "applied", results["e1"]["status"]
    assert_equal "applied", results["s1"]["status"]
    assert_equal "in_review", results["s1"].dig("data", "count_status")
    assert count.reload.in_review?
    assert_equal 9, count.lines.find_by!(item: @gloves).counted_quantity

    # The other queue sends the same two again: answered as applied, nothing recorded twice.
    assert_no_difference -> { AuditEvent.where(action: "stock_count.submitted").count } do
      offline([ entry, submit ])
    end
    assert(response.parsed_body["results"].all? { |r| r["status"] == "applied" })

    # And the web outbox sends the entry to the counting screen's endpoint: already saved, so not refused.
    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "e1", line_id: count.lines.find_by!(item: @gloves).id, quantity: "9", mode: "set" }, as: :json
    assert_response :success
    assert response.parsed_body["replayed"]
    # A new entry after counting closed still is.
    post stock_count_entries_path(count, **org, format: :json), params: { client_uuid: "late", line_id: count.lines.find_by!(item: @gloves).id, quantity: "1" }, as: :json
    assert_response :conflict
  end

  test "finishing offline a count that was finished meanwhile is done; one that was cancelled is a conflict" do
    count = start_count
    sign_in @user
    Counts::Workflow.submit!(count:, actor: @owner)
    assert_no_difference -> { AuditEvent.where(action: "stock_count.submitted").count } do
      offline([ { id: "s2", type: "count.submit", payload: { count_id: count.id } } ])
    end
    assert_equal "applied", response.parsed_body.dig("results", 0, "status")

    cancelled = start_count
    Counts::Workflow.void!(count: cancelled, actor: @owner, reason: "Wrong shelf")
    offline([ { id: "s3", type: "count.submit", payload: { count_id: cancelled.id } } ])
    result = response.parsed_body.dig("results", 0)
    assert_equal "conflict", result["status"]
    assert_equal "This count was cancelled.", result["message"]
  end

  test "pressing Done counting twice finishes once" do
    count = start_count
    sign_in @user
    assert_difference -> { AuditEvent.where(action: "stock_count.submitted").count }, 1 do
      2.times { post submit_stock_count_path(count, **org) }
    end
    assert_redirected_to finished_stock_count_path(count, **org)
  end
end
