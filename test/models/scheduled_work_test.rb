require "test_helper"

# The recurring jobs in config/recurring.yml, run the way Solid Queue runs them.
class ScheduledWorkTest < ActiveSupport::TestCase
  setup do
    @org, @user, @owner = setup_org
    @shelf = create_location(@org, name: "Shelf")
  end

  test "recurring counts start due templates once and advance the schedule" do
    gloves = create_item(@org, name: "Gloves")
    tape = create_item(@org, name: "Tape")
    stock!(gloves, @shelf, 5)
    stock!(tape, @shelf, 5)
    StockLevel.where(item: gloves, location: @shelf).update_all(last_counted_at: 1.day.ago) # test setup; StockLevel is read-only in app code

    template = @org.count_templates.create!(name: "Daily cycle", frequency: "daily", interval: 1, cycle_size: 1,
                                            next_run_on: Date.current, created_by: @user)
    later = @org.count_templates.create!(name: "Not yet", frequency: "weekly", interval: 1, next_run_on: Date.current + 3, created_by: @user)

    RecurringCountsJob.perform_now
    count = @org.stock_counts.sole
    assert_equal template, count.count_template
    assert count.in_progress?
    assert_equal [ tape.id ], count.lines.pluck(:item_id), "cycle counts pick the never-counted item first"
    assert_equal Date.current + 1, template.reload.next_run_on
    assert_equal Date.current + 3, later.reload.next_run_on

    RecurringCountsJob.perform_now
    assert_equal 1, @org.stock_counts.count, "running again the same day creates nothing"
  end

  test "daily alerts flag expiring lots, overdue maintenance and overdue counts once" do
    milk = create_item(@org, name: "Milk", track_lots: true)
    lot = milk.lots.create!(organization: @org, number: "L1", expires_on: Date.current + 2)
    post_stock(@org, @owner, ledger_line(milk, @shelf, 4, lot:))

    saw = create_item(@org, name: "Saw", item_type: "equipment", serialized: true)
    saw.item_units.create!(organization: @org, serial_number: "SAW-1", status: "in_stock", location: @shelf, maintenance_due_on: Date.current - 1)
    saw.item_units.create!(organization: @org, serial_number: "SAW-2", status: "retired", maintenance_due_on: Date.current - 1) # never used again

    form = Counts::Create.new(organization: @org, actor: @owner, name: "Late count", due_on: Date.current - 1)
    assert form.save

    2.times { DailyAlertsJob.perform_now }

    open = Alert.open.where(organization: @org)
    assert_equal 1, open.where(kind: "expiring").count
    assert_equal 1, open.where(kind: "maintenance_due").count, "a retired unit isn't due for maintenance"
    assert_equal 1, open.where(kind: "count_overdue").count
    assert_match "lot L1", open.find_by!(kind: "expiring").title
  end
end
