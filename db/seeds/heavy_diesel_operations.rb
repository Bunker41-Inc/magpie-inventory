class HeavyDieselSeed
  # Plays HISTORY_DAYS of a busy heavy diesel stores, day by day, through the
  # app's own operations: tools checked out and back in, purchase orders from
  # draft through approval to receipt and put-away, pick lists staged to bays
  # and a job site, weekly cycle counts from a template, adjustment approvals,
  # rebuilt components installed by serial number and oil drawn by lot.
  #
  # Each event runs with the clock set to when it happened, in time order, so
  # balances, history and timestamps agree. Events run against the stock as it
  # is at that moment and skip what isn't possible (an empty shelf). Anything
  # due after now is left as it would be: orders on the way, tools still out,
  # requests waiting for approval.
  module Operations
    Event = Struct.new(:time, :seq, :block)

    DEPARTMENTS = { "HT" => "Raw materials yard", "WL" => "Raw materials yard", "SPC" => "Steelmaking: slag handling",
                    "LC" => "Steelmaking: ladle transport", "DZ" => "Coke yard", "MG" => "Roads and services",
                    "FL" => "Shipping and finishing", "CR" => "Mobile maintenance", "WT" => "Roads and services" }.freeze
    FLEET_UNITS = %w[HT-02 HT-04 HT-05 HT-09 HT-11 WL-01 WL-05 SPC-1 SPC-4 LC-1 LC-3 DZ-1 MG-2 FL-03 FL-08 CR-2 WT-1].freeze
    HAUL_TRUCKS = (1..12).map { |n| format("HT-%02d", n) }.freeze

    # Longer jobs and projects. start: days from today; at: :site, a service bay number or nil;
    # reman: rebuilt components installed when the job starts.
    PROJECTS = [
      { key: :site, name: "No. 7 blast furnace reline: mobile equipment support", client: "Iron making", start: -42, days: 80, at: :site,
        categories: [ "Hydraulics", "Filters", "Fasteners", "Electrical", "Ground engaging & undercarriage" ],
        notes: "Loaders, cranes and carriers working the reline. Parts are staged at the site container." },
      { name: "Haul truck HT-07 engine in-frame rebuild", client: "Raw materials yard", start: -56, days: 16, at: 2,
        categories: %w[Engine Filters Fasteners], reman: [ [ "Fuel injector, remanufactured", 6 ], [ "Turbocharger, remanufactured", 1 ] ] },
      { key: :pm, name: "Fall PM program: haul fleet 500-hour services", client: "Mobile maintenance", start: -50, days: 75, at: 6,
        categories: %w[Filters], notes: "Service kits are picked to bay 6 on Mondays and Wednesdays." },
      { name: "Wheel loader WL-03 transmission replacement", client: "Raw materials yard", start: -38, days: 6, at: 3,
        categories: %w[Drivetrain Filters], reman: [ [ "Torque converter, remanufactured", 1 ], [ "Transmission control valve, remanufactured", 1 ] ] },
      { name: "Crane CR-1 annual certification", client: "Mobile maintenance", start: -31, days: 2, at: nil, categories: %w[Brakes Electrical Hydraulics] },
      { name: "Slag pot carrier SPC-3 major overhaul", client: "Steelmaking: slag handling", start: -26, days: 45, at: 1,
        categories: [ "Hydraulics", "Drivetrain", "Brakes", "Steering & suspension" ],
        reman: [ [ "Hydraulic pump, piston, remanufactured", 1 ], [ "Suspension cylinder, remanufactured", 2 ] ] },
      { name: "Ladle carrier LC-2 hydraulic hose replacement", client: "Steelmaking: ladle transport", start: -19, days: 3, at: 4, categories: %w[Hydraulics] },
      { name: "Water truck WT-2 pump rebuild", client: "Roads and services", start: -15, days: 4, at: 5, categories: %w[Hydraulics], cancelled: true,
        notes: "Cancelled: the truck is being replaced." },
      { name: "Dozer DZ-2 undercarriage rebuild", client: "Coke yard", start: -11, days: 21, at: 5,
        categories: [ "Ground engaging & undercarriage", "Fasteners" ] },
      { key: :loco, name: "Locomotive 44 traction motor change-out", client: "Rail operations", start: 6, days: 5, at: nil,
        categories: %w[Electrical Drivetrain], reserve: true },
      { name: "Forklift fleet annual inspections", client: "Shipping and finishing", start: 13, days: 10, at: nil, categories: %w[Brakes Filters] }
    ].freeze

    # Shorter work orders: task, categories the parts come from, rebuilt component installed.
    REPAIRS = [
      [ "front brake reline", %w[Brakes Fasteners] ],
      [ "turbocharger replacement", %w[Engine Filters], "Turbocharger, remanufactured" ],
      [ "steering cylinder reseal", [ "Hydraulics", "Steering & suspension" ] ],
      [ "alternator replacement", %w[Electrical], "Alternator, remanufactured" ],
      [ "final drive seal replacement", %w[Drivetrain] ],
      [ "hydraulic pump replacement", %w[Hydraulics Filters], "Hydraulic pump, piston, remanufactured" ],
      [ "A/C repair", [ "Cab & body", "Electrical" ] ],
      [ "starter replacement", %w[Electrical], "Starter, remanufactured" ],
      [ "DEF system repair", [ "Exhaust & aftertreatment", "Electrical" ] ],
      [ "injector replacement", %w[Engine Filters], "Fuel injector, remanufactured" ],
      [ "cutting edge and teeth change", [ "Ground engaging & undercarriage", "Fasteners" ] ],
      [ "air compressor replacement", %w[Brakes], "Air compressor, remanufactured" ],
      [ "coolant leak repair", %w[Engine] ]
    ].freeze

    FIELD_CALLS = [ "hose burst at the coke yard", "won't start at the slag yard", "air leak at the rail yard", "lights out on the ore dock road",
                    "coupler leaking at the scrap yard", "warning light at the BOF ramp" ].freeze
    DAMAGE = [ [ "damage", "Box dropped in the wash bay; threads damaged" ], [ "damage", "Water came through the roof over the aisle; parts rusted" ],
               [ "loss", "Shelf short after the weekend; not found in the bays" ], [ "damage", "Bag split; contaminated with grit" ] ].freeze
    RETURN_NOTES = [ "Cracked housing", "Case missing", "Display flickers", "Bent; tagged out for repair" ].freeze

    def play_history
      @real_now = Time.current
      @agenda = Hash.new { |hash, day| hash[day] = [] }
      @seq = @keys = 0
      @clock = nil
      prepare_pools
      schedule_jobs
      schedule(@opened_at + 4.hours) { create_count_template }

      (@opened_at.to_date..@zone.today).each do |day|
        plan_day(day) if day.on_weekday?
        plan_work_in_progress(day) if day == @zone.today
        run_day(day)
        say "Played the week of #{day.to_fs(:long)}" if day.monday?
      end
      @agenda.clear # what's due after now hasn't happened yet
      say "Played #{HISTORY_DAYS} days of operations"
    end

    private

    # ---- the clock ---------------------------------------------------------------

    def schedule(time, &block)
      time = @clock + 1 if @clock && time <= @clock
      @agenda[time.to_date] << Event.new(time, @seq += 1, block)
    end

    def run_day(day)
      queue = @agenda[day]
      until queue.empty?
        event = queue.min_by { |e| [ e.time, e.seq ] }
        queue.delete(event)
        next if event.time > @real_now
        @clock = event.time
        at(event.time) { event.block.call }
      end
      @agenda.delete(day)
    end

    def time_on(day, from, to)
      @zone.local(day.year, day.month, day.day) + @r.rand((from * 3600).to_i..(to * 3600).to_i)
    end

    def workday_after(day, count = 1)
      count.times { day += 1; day += 1 until day.on_weekday? }
      day
    end

    def plan_day(day)
      @r.rand(4..7).times { schedule(time_on(day, 7.5, 16)) { work_order_usage } }
      schedule(time_on(day, 8, 15)) { field_call } if @r.rand < 0.7
      @r.rand(5..9).times { schedule(time_on(day, 6.75, 15.5)) { check_out_tool } }
      schedule(time_on(day, 6.9, 7.1)) { pm_kit } if day.monday? || day.wednesday?
      schedule(time_on(day, 10, 11)) { oil_draw } if day.monday? || day.wednesday? || day.friday?
      schedule(time_on(day, 7.2, 7.5)) { site_kit } if day.tuesday? || day.friday?
      schedule(time_on(day, 13, 13.5)) { restock_trucks } if day.wednesday?
      schedule(time_on(day, 8.5, 9)) { lend_loaners } if day.monday? || day.thursday?
      schedule(time_on(day, 6.8, 6.95)) { start_cycle_count } if day.monday?
      schedule(time_on(day, 10, 15)) { request_adjustment } if day.thursday? || (day.monday? && @r.rand < 0.5)
      if day.tuesday? || day.thursday?
        2.times { |i| key = @vendor_rotation.next; schedule(time_on(day, 9 + i, 9.8 + i)) { raise_po(key) } }
      end
      schedule(time_on(day, 9, 10)) { raise_po(:cab, cancel: true) } if day == workday_after(@opened_at.to_date, 20)
      schedule(time_on(day, 11, 12)) { order_rebuilt } if day.thursday?
    end

    # ---- helpers -------------------------------------------------------------------

    def prepare_pools
      @items = @org.items.includes(:unit, :item_packs).index_by(&:id)
      @pools = Hash.new { |hash, category| hash[category] = [] }
      @catalog.each do |entry|
        next if entry[:row][:serialized] || entry[:row][:track_lots] || !%i[shelf yard].include?(entry[:place])
        @pools[entry[:family].category.first] << entry[:id]
      end
      @all_parts = @pools.values.flatten
      @chemicals = @catalog.select { |e| e[:place] == :flammables }.map { |e| e[:id] }
      @oils = @catalog.select { |e| e[:place] == :oil_room }.map { |e| e[:id] }
      @loaners = @catalog.select { |e| e[:family].category == [ "Tools", "Loaner equipment" ] }.map { |e| e[:id] }
      @crib_units = @org.item_units.in_stock.where(location: @tool_crib).order(:id).pluck(:id)
      @truck_items = @org.reorder_levels.where(location: @trucks[1]).order(:id).pluck(:item_id)
      @vendor_rotation = (VENDORS.keys - %i[tools]).cycle
      @on_order = Set.new
    end

    def member(key) = @people.fetch(key)
    def next_key(kind) = "kestrel-#{kind}-#{@keys += 1}"

    def on_hand(item, location, lot = nil)
      StockLevel.where(organization_id: @org.id, item_id: item.id, location_id: location.id, lot_id: lot&.id).pick(:quantity) || BigDecimal(0)
    end

    def line(item, location, quantity, reason, lot: nil, unit: nil)
      Inventory::Ledger::Line.new(item:, location:, quantity:, reason:, lot:, item_unit: unit)
    end

    def post(kind, lines, actor:, job: nil, note: nil)
      return if lines.empty?
      Inventory::Ledger.post!(organization: @org, actor:, kind:, idempotency_key: next_key(kind), lines:, job:, note:)
    end

    # Up to `count` of these items with at least `minimum` on hand at home.
    def stocked(ids, count, minimum: 1)
      ids.sample(count * 3, random: @r).select { |id| on_hand(@items[id], @home[id]) >= minimum }.first(count)
    end

    # The lot to take from: the first to expire that hasn't, with enough left.
    def lot_with(item, location, quantity)
      item.lots.where("expires_on IS NULL OR expires_on >= ?", Date.current).ordered_fefo.find { |lot| on_hand(item, location, lot) >= quantity }
    end

    # A delivery's lot number and expiry date, as printed on the drum or tube.
    def new_lot_number(item)
      number = nil
      number = format("L%02d%04d", Date.current.year % 100, @r.rand(10_000)) until number && !item.lots.exists?(number:)
      number
    end

    def lot_expiry(item) = Date.current + (item.name.match?(/exhaust fluid/i) ? @r.rand(365..540) : @r.rand(540..1_460))

    # Serial numbers on the rebuilt components in a delivery.
    def new_serials(item, count)
      serials = Set.new
      serials << serial_for(item.name, item.name.include?("remanufactured")) while serials.size < count
      taken = item.item_units.where("lower(serial_number) IN (?)", serials.map(&:downcase)).pluck(:serial_number)
      taken.empty? ? serials.to_a.join("\n") : new_serials(item, count)
    end

    # ---- jobs ------------------------------------------------------------------------

    def schedule_jobs
      today = @zone.today
      @jobs = (PROJECTS + work_orders).map do |spec|
        job = { spec:, starts: today + spec[:start], ends: today + spec[:start] + spec[:days] - 1, status: nil, record: nil }
        created = [ job[:starts] - @r.rand(4..9), @opened_at.to_date ].max
        schedule(created == @opened_at.to_date ? @opened_at + 3.hours + @r.rand(1_800) : time_on(created, 9, 11)) { create_job(job) }
        if spec[:cancelled]
          schedule(time_on(job[:starts] - 1, 14, 15)) { set_job_status(job, "cancelled") }
        else
          schedule(time_on(job[:starts], 6.5, 6.9)) { set_job_status(job, "active") } if job[:starts] > created
          schedule(time_on(job[:starts], 9.5, 11)) { install_rebuilt(job) } if spec[:reman]
          schedule(time_on(job[:ends], 15, 16.5)) { set_job_status(job, "completed") }
        end
        job
      end
    end

    def work_orders
      number = 48_200
      Array.new(18) do |i|
        task, categories, reman = REPAIRS[i % REPAIRS.size]
        unit = FLEET_UNITS.sample(random: @r)
        number += @r.rand(7..60)
        { name: "WO-#{number} · #{unit} #{task}", client: DEPARTMENTS.fetch(unit[/\A[A-Z]+/]), start: -57 + (i * 3.4).round,
          days: @r.rand(1..3), at: @r.rand(1..5), categories:, reman: reman && [ [ reman, 1 ] ] }
      end
    end

    def create_job(job)
      spec = job[:spec]
      status = job[:starts] <= Date.current ? "active" : "planned"
      location = spec[:at] == :site ? @site : spec[:at] && @bays[spec[:at] - 1]
      job[:record] = @org.jobs.create!(name: spec[:name], client_name: spec[:client], location:, status:, starts_on: job[:starts],
                                       ends_on: job[:ends], notes: spec[:notes], created_by: member(spec[:key] ? :superintendent : :lead).user)
      job[:status] = status
      reserve_for(job) if spec[:reserve]
    end

    def set_job_status(job, status)
      return unless job[:record] && job[:status] != status
      job[:record].update!(status:)
      job[:status] = status
    end

    def active_jobs = @jobs.select { |j| j[:status] == "active" }
    def job_for(key) = @jobs.find { |j| j[:spec][:key] == key && j[:status] == "active" }

    # Parts set aside for a job that hasn't started.
    def reserve_for(job)
      stocked(job[:spec][:categories].flat_map { |f| @pools[f] }, 4, minimum: 2).each do |id|
        job[:record].reservations.create!(organization: @org, item: @items[id], location: @home[id], quantity: @r.rand(1..2), created_by: member(:lead).user)
      end
    end

    # Rebuilt components are picked from the cage by serial number for the job,
    # and the pick list takes them out of stock against it.
    def install_rebuilt(job)
      return unless job[:status] == "active"
      picks = job[:spec][:reman].filter_map do |name, count|
        units = @org.item_units.in_stock.where(location: @cage).joins(:item).where("items.name LIKE ?", "#{name}%").order(:id).to_a
        units.group_by(&:item_id).values.max_by(&:size)&.first(count)
      end
      return if picks.empty?
      list = @org.pick_lists.new(name: "Rebuilt components · #{job[:spec][:name][/\b(?:HT|WL|SPC|LC|DZ|MG|FL|CR|WT)-\d+/]}", outcome: "deduct",
                                 job: job[:record], assigned_to: member(:clerk).user, due_on: Date.current, created_by: member(:lead).user,
                                 notes: "Cores go back to the vendor for credit")
      picks.each_with_index { |units, i| list.lines.build(item: @items[units.first.item_id], location: @cage, quantity_requested: units.size, position: i) }
      list.save!
      Picking::Workflow.ready!(list:, actor: member(:lead))
      list.lines.zip(picks).each { |line, units| units.each { |unit| Picking::Workflow.pick!(list:, actor: member(:clerk), line:, unit:) } }
      Picking::Workflow.complete!(list:, actor: member(:clerk))
    end

    # ---- parts used ---------------------------------------------------------------

    def work_order_usage
      job = active_jobs.reject { |j| j[:spec][:key] == :site }.sample(random: @r) if @r.rand < 0.65
      ids = job ? job[:spec][:categories].flat_map { |f| @pools[f] } : @all_parts
      lines = stocked(ids, @r.rand(1..3)).map do |id|
        item = @items[id]
        line(item, @home[id], -[ @r.rand(1..4), on_hand(item, @home[id]).floor ].min, "usage")
      end
      if @r.rand < 0.2 && (id = @chemicals.sample(random: @r)) && (lot = lot_with(@items[id], @flammables, 1))
        lines << line(@items[id], @flammables, -1, "usage", lot:)
      end
      note = job ? nil : "Work order WO-#{@r.rand(48_000..49_400)}"
      post("adjustment", lines, actor: member(%i[marc tom].sample(random: @r)), job: job&.dig(:record), note:)
    end

    def field_call
      truck = @trucks[1]
      lines = @truck_items.sample(@r.rand(1..2), random: @r).filter_map do |id|
        have = on_hand(@items[id], truck)
        line(@items[id], truck, -[ @r.rand(1..2), have.floor ].min, "usage") if have >= 1
      end
      post("adjustment", lines, actor: member(:field_tech), note: "Field call: #{FLEET_UNITS.sample(random: @r)}, #{FIELD_CALLS.sample(random: @r)}")
    end

    # Oil and grease for the PM program, dispensed by stores from the oldest good lot.
    def oil_draw
      job = job_for(:pm) or return
      lines = @oils.sample(3, random: @r).filter_map do |id|
        item = @items[id]
        quantity = item.decimal_places.zero? ? @r.rand(2..6) : @r.rand(20..80)
        lot = lot_with(item, @oil_room, quantity) or next
        line(item, @oil_room, -quantity, "usage", lot:)
      end
      post("adjustment", lines, actor: member(:lead), job: job[:record], note: "500-hour service #{HAUL_TRUCKS.sample(random: @r)}")
    end

    def restock_trucks
      @trucks.each do |truck|
        lines = @org.reorder_levels.where(location: truck).order(:id).flat_map do |level|
          item = @items[level.item_id]
          have = on_hand(item, truck)
          next [] if have > level.min_quantity
          quantity = [ level.min_quantity * 2 - have, on_hand(item, @home[item.id]) - 1 ].min.floor
          next [] if quantity < 1
          [ line(item, @home[item.id], -quantity, "transfer_out"), line(item, truck, quantity, "transfer_in") ]
        end
        post("transfer", lines, actor: member(:lead), note: "Restock #{truck.name.downcase}")
      end
    end

    # Members' bigger write-offs wait for a manager.
    def request_adjustment(decide: true)
      id = stocked(@pools["Fasteners"] + @pools["Hydraulics"], 1, minimum: 15).first or return
      item, home = @items[id], @home[id]
      reason, note = DAMAGE.sample(random: @r)
      adjustment = Inventory::Adjustment.new(change: "remove", quantity: @r.rand(11..[ 30, on_hand(item, home).to_i ].min).to_s, reason:, note:)
      adjustment.organization, adjustment.actor, adjustment.item, adjustment.location = @org, member(%i[marc tom clerk].sample(random: @r)), item, home
      adjustment.idempotency_key = next_key("adjust")
      adjustment.save or raise "Adjustment failed: #{adjustment.errors.full_messages.to_sentence}"
      request = adjustment.request
      schedule(time_on(workday_after(Date.current), 8.2, 8.8)) { decide_adjustment(request) } if request && decide
    end

    def decide_adjustment(request)
      if @r.rand < 0.15
        Inventory::AdjustmentApproval.reject!(request:, actor: member(:lead), reason: "Found the box in bay 3; it's back on the shelf")
      else
        Inventory::AdjustmentApproval.approve!(request:, actor: member(:lead))
      end
    rescue Inventory::AdjustmentApproval::Error, Inventory::Ledger::Error
      Inventory::AdjustmentApproval.reject!(request: request.reload, actor: member(:lead), reason: "Not that many left on the shelf; count it first")
    end

    # ---- tool crib -------------------------------------------------------------------

    def check_out_tool
      return if @crib_units.empty?
      unit = ItemUnit.find(@crib_units.delete(@crib_units.sample(random: @r)))
      person, job = holder
      today = Date.current
      roll = @r.rand
      due = roll < 0.45 ? today : workday_after(today, roll < 0.85 ? @r.rand(1..3) : @r.rand(5..10))
      due_at = @zone.local(due.year, due.month, due.day, 16, 30)
      form = Checkouts::CheckOut.new(organization: @org, actor: member(:clerk), item: @items[unit.item_id], location: @tool_crib, item_unit: unit,
                                     person:, job:, due_at:, condition_out: unit.condition, idempotency_key: next_key("checkout"))
      form.save or raise "Check-out failed: #{form.errors.full_messages.to_sentence}"
      plan_return(form.checkout, due_at)
    end

    def holder
      roll = @r.rand
      if roll < 0.15 && (job = active_jobs.sample(random: @r)) then [ nil, job[:record] ]
      elsif roll < 0.25 then [ Person.for_user(@org, member(%i[marc tom].sample(random: @r)).user), nil ]
      elsif roll < 0.3 then [ @contractors.sample(random: @r), nil ]
      else [ @crew.sample(random: @r), nil ]
      end
    end

    # Most come back on time; some late, a few are still out and one or two go missing.
    def plan_return(checkout, due_at)
      roll = @r.rand
      if roll < 0.8
        schedule([ due_at - @r.rand(600..14_400), Time.current + 900 ].max) { return_tool(checkout) }
      elsif roll < 0.95
        schedule(time_on(workday_after(due_at.to_date, @r.rand(1..6)), 7, 15)) { return_tool(checkout) }
      elsif roll < 0.985
        nil # still out
      else
        schedule(time_on(workday_after(due_at.to_date, 3), 9, 11)) { return_tool(checkout, outcome: "lost", notes: "Not found after a search of the bays and yard") }
      end
    end

    def return_tool(checkout, outcome: "returned", notes: nil, quantity: nil)
      roll = @r.rand
      condition, notes = [ "damaged", RETURN_NOTES.sample(random: @r) ] if outcome == "returned" && roll < 0.04
      condition ||= outcome == "returned" ? (roll < 0.1 ? "fair" : "good") : nil
      form = Checkouts::CheckIn.new(checkout:, actor: member(:clerk), idempotency_key: next_key("return"), outcome:, condition:, notes:, quantity:)
      form.save or raise "Check-in failed: #{form.errors.full_messages.to_sentence}"
      @crib_units << checkout.item_unit_id if checkout.item_unit_id && outcome == "returned"
    end

    # Padlocks, cones and chocks go out by the handful and don't all come back at once.
    def lend_loaners
      return if @loaners.empty? # a small catalog (ITEMS=…) may have none
      item = @items[@loaners.sample(random: @r)]
      have = on_hand(item, @tool_crib).to_i
      return if have < 4
      job = job_for(:site) if @r.rand < 0.5
      job ||= active_jobs.sample(random: @r)
      quantity = [ @r.rand(4..12), have ].min
      due = workday_after(Date.current, @r.rand(3..8))
      form = Checkouts::CheckOut.new(organization: @org, actor: member(:clerk), item:, location: @tool_crib, quantity: quantity.to_s,
                                     person: (@crew.sample(random: @r) unless job), job: job&.dig(:record),
                                     due_at: @zone.local(due.year, due.month, due.day, 16, 30), idempotency_key: next_key("checkout"))
      form.save or raise "Check-out failed: #{form.errors.full_messages.to_sentence}"
      checkout = form.checkout
      back = quantity - @r.rand(0..2)
      first = time_on(workday_after(due, [ 0, 0, 1, 2 ].sample(random: @r)), 8, 15)
      schedule(first) { return_tool(checkout, quantity: back.to_s) }
      return if back == quantity
      roll = @r.rand
      if roll < 0.5
        schedule(time_on(workday_after(first.to_date, @r.rand(2..5)), 8, 15)) { return_tool(checkout, quantity: (quantity - back).to_s) }
      elsif roll < 0.8
        schedule(time_on(workday_after(first.to_date, 2), 9, 11)) { return_tool(checkout, outcome: "lost", quantity: (quantity - back).to_s, notes: "Left on site") }
      end
    end

    # ---- pick lists --------------------------------------------------------------------

    def pm_kit(stage: :complete)
      job = job_for(:pm) or return
      ids = stocked(@pools["Filters"], @r.rand(4..8), minimum: 2)
      lines = ids.map { |id| [ id, @r.rand(1..2) ] }
      # Oil and grease too, picked from the lot that expires first.
      lines += @oils.sample(2, random: @r).map { |id| [ id, @items[id].decimal_places.zero? ? @r.rand(2..4) : @r.rand(20..40) ] }
      kit = create_kit("500-hour service kit · #{HAUL_TRUCKS.sample(random: @r)}", job, @bays[5], lines)
      run_kit(kit, stage, user: member(:tom))
    end

    def site_kit(stage: :complete)
      job = job_for(:site) or return
      ids = stocked(job[:spec][:categories].flat_map { |f| @pools[f] }, @r.rand(10..25), minimum: 3)
      lines = ids.map { |id| [ id, @items[id].category.name.match?(/Bolts|Nuts|Pins/) ? @r.rand(10..40) : @r.rand(1..3) ] }
      kit = create_kit("Reline site resupply #{Date.current.strftime('%b %-d')}", job, @site, lines)
      run_kit(kit, stage, user: member(:marc))
    end

    # Kits are moved to where the work is; with nowhere given, picked stock is used up.
    def create_kit(name, job, destination, lines)
      return if lines.empty?
      list = @org.pick_lists.new(name:, outcome: destination ? "move" : "deduct", destination_location: destination, job: job[:record],
                                 assigned_to: member(:clerk).user, due_on: Date.current, created_by: member(:lead).user)
      lines.each_with_index do |(id, quantity), i|
        have = StockLevel.where(organization_id: @org.id, item_id: id, location_id: @home[id].id).sum(:quantity) # every lot
        list.lines.build(item: @items[id], location: @home[id], quantity_requested: [ quantity, have.floor - 1 ].min.clamp(1..), position: i)
      end
      list.save!
      list
    end

    # Ready, picked a line at a time, completed, and used at the bay or site later.
    def run_kit(list, stage, user:)
      return unless list
      return if stage == :draft
      if stage != :complete
        Picking::Workflow.ready!(list:, actor: member(:lead))
        list.lines.first(list.lines.size / 2).each { |l| pick_line(list, l) } if stage == :picking
        return
      end
      started = Time.current
      schedule(started + 300) { Picking::Workflow.ready!(list:, actor: member(:lead)) }
      list.lines.each_with_index { |l, i| schedule(started + 1_200 + i * @r.rand(60..180)) { pick_line(list, l) } }
      schedule(started + 1_500 + list.lines.size * 180) do
        # Other work can use some of what was picked before the list is completed; as completing would then ask, the
        # clerk lowers those lines to what's still on the shelf. Which work comes first depends on the dates.
        list.reload.lines.each do |l|
          left = on_hand(l.item, l.location, l.lot)
          next unless l.quantity_picked > left && !l.item.serialized?
          Picking::Workflow.pick!(list:, actor: member(:clerk), line: l, quantity: left.to_s("F"), mode: "set")
        end
        next unless list.reload.lines.any? { |l| l.quantity_picked.positive? }
        Picking::Workflow.complete!(list:, actor: member(:clerk), shortage_reason: "Not on the shelf")
        day = list.destination_location == @site ? workday_after(Date.current, @r.rand(0..1)) : Date.current
        schedule(time_on(day, 10, 15)) { use_kit(list, user) }
      end
    end

    def pick_line(list, line)
      line = line.reload
      want = line.quantity_requested
      want -= 1 if want > 1 && @r.rand < 0.08
      return if line.item.track_lots? && line.lot.nil?
      quantity = [ want, on_hand(line.item, line.location, line.lot) ].min
      Picking::Workflow.pick!(list:, actor: member(:clerk), line:, quantity: quantity.to_s("F"), mode: "set") if quantity.positive?
    end

    # Members use up to 10 of anything at a time (more would need approval).
    def use_kit(list, user)
      to = list.destination_location
      lines = list.lines.includes(:item, :lot).filter_map do |l|
        have = on_hand(l.item, to, l.lot)
        quantity = [ l.quantity_picked, have, 10 ].min
        quantity = (quantity * @r.rand(0.6..1.0)).ceil if to == @site
        line(l.item, to, -quantity, "usage", lot: l.lot) if quantity.positive?
      end
      post("adjustment", lines, actor: user, job: list.job, note: list.name)
    end

    # ---- purchasing ------------------------------------------------------------------

    # Orders what's low from one vendor: submitted, approved (by the
    # superintendent the next morning when it's over the threshold), placed,
    # received into Receiving and put away.
    def raise_po(key, items: nil, limit: @r.rand(6..25), submit: true, place: true, cancel: false, notes: nil)
      vendor = @vendors.fetch(key)
      items ||= @org.items.where(vendor:, archived_at: nil).where("quantity_on_hand <= min_quantity")
                    .where.not(id: @on_order.to_a).order(:number).limit(limit).pluck(:id).map { |id| @items[id] }
      return if items.empty?
      po = @org.purchase_orders.new(vendor:, ship_to_location: @receiving, created_by: member(:lead).user, notes:,
                                    expected_on: workday_after(Date.current, vendor.lead_time_days + 1))
      items.each_with_index do |item, i|
        per = item.order_pack&.quantity || 1
        packages = [ ((item.reorder_quantity || item.min_quantity || per) / per).ceil, 1 ].max
        po.lines.build(item:, quantity_ordered: packages, unit_cost: ((item.cost || 0) * per).round(2), units_per_package: per,
                       vendor_sku: item.vendor_sku, position: i)
      end
      po.tax = (po.lines.sum(&:line_total) * BigDecimal("0.13")).round(2)
      po.shipping = [ 0, 0, 45, 85, 140 ].sample(random: @r)
      po.save!
      @on_order.merge(items.map(&:id))
      return po unless submit

      Purchasing::Workflow.submit!(po:, actor: member(:lead))
      if cancel
        schedule(time_on(workday_after(Date.current), 9, 10)) do
          po.update!(notes: "Vendor can't supply the glass until spring; reordering from another supplier")
          Purchasing::Workflow.cancel!(po:, actor: member(:lead))
          @on_order.subtract(items.map(&:id))
        end
      elsif po.pending_approval?
        schedule(time_on(workday_after(Date.current), 8.1, 8.4)) do
          Purchasing::Workflow.approve!(po:, actor: member(:superintendent))
          schedule(Time.current + @r.rand(1_800..3_600)) { place_order(po) }
        end
      elsif place
        schedule(Time.current + @r.rand(600..1_800)) { place_order(po) }
      end
      po
    end

    # Rebuilt components that have run low, from one vendor a week: they arrive
    # with serial numbers, and the cores go back with the driver.
    def order_rebuilt
      key = (@rebuilt_rotation ||= %i[engine hydraulics electrical brakes].cycle).next
      items = @org.items.where(vendor: @vendors.fetch(key), serialized: true).where("quantity_on_hand <= min_quantity")
                  .where.not(id: @on_order.to_a).order(:number).limit(3).pluck(:id).map { |id| @items[id] }
      raise_po(key, items:, notes: "Rebuilt components. Cores go back with the driver for credit.") if items.any?
    end

    def place_order(po)
      Purchasing::Workflow.mark_ordered!(po:, actor: member(:lead))
      late = @r.rand < 0.15 ? @r.rand(2..6) : @r.rand(0..1)
      schedule(time_on(workday_after(Date.current, po.vendor.lead_time_days + late), 8, 14)) { receive(po, partial: @r.rand < 0.15) }
    end

    def receive(po, partial: false)
      lines = po.reload.lines.select { |l| l.outstanding.positive? }
      arriving = partial && lines.size > 1 ? lines.sample(@r.rand(1..lines.size - 1), random: @r) : lines
      lots, expiries = {}, {}
      arriving.select { |l| @items[l.item_id].track_lots? }.each do |l|
        lots[l.id], expiries[l.id] = new_lot_number(@items[l.item_id]), lot_expiry(@items[l.item_id]).iso8601
      end
      serials = arriving.select { |l| @items[l.item_id].serialized? }.to_h { |l| [ l.id, new_serials(@items[l.item_id], l.stock_quantity(l.outstanding).to_i) ] }
      receipt = Purchasing::Receive.call(po:, actor: member(:clerk), location: @receiving, quantities: arriving.to_h { |l| [ l.id, l.outstanding.to_s("F") ] },
                                         lots:, lot_expiries: expiries, serials:, idempotency_key: next_key("receive"),
                                         notes: (arriving.size < lines.size ? "Rest on backorder" : nil)).receipt
      schedule(Time.current + @r.rand(2_400..9_000)) { put_away(receipt) }
      if arriving.size < lines.size
        later = time_on(workday_after(Date.current, @r.rand(3..7)), 8, 14)
        if @r.rand < 0.6
          schedule(later) { receive(po) }
        else
          schedule(later) { Purchasing::Workflow.close!(po:, actor: member(:lead)); @on_order.subtract(po.lines.map(&:item_id)) }
        end
      else
        @on_order.subtract(po.lines.map(&:item_id))
      end
    end

    def put_away(receipt)
      lines = receipt.lines.includes(:purchase_order_line, :lot).flat_map do |rl|
        item = @items[rl.purchase_order_line.item_id]
        if rl.item_unit_ids.any?
          rl.units.flat_map { |unit| [ line(item, @receiving, -1, "transfer_out", unit:), line(item, @home[item.id], 1, "transfer_in", unit:) ] }
        else
          quantity = rl.purchase_order_line.stock_quantity(rl.quantity)
          [ line(item, @receiving, -quantity, "transfer_out", lot: rl.lot), line(item, @home[item.id], quantity, "transfer_in", lot: rl.lot) ]
        end
      end
      post("transfer", lines, actor: member(:clerk), note: "Put away #{receipt.purchase_order.reference}")
    end

    # ---- counts ----------------------------------------------------------------------

    def create_count_template
      first_monday = @opened_at.to_date + 1
      first_monday += 1 until first_monday.monday?
      @template = @org.count_templates.create!(name: "Weekly cycle count: stores aisles", frequency: "weekly", interval: 1,
                                               cycle_size: 150, scope: { "location_ids" => @aisles.map(&:id) }, next_run_on: first_monday,
                                               assignee_user_ids: [ member(:clerk).user_id ], created_by: member(:lead).user)
    end

    # Started from the template first thing Monday, counted through the day,
    # reviewed and completed by the stores lead Tuesday morning. When the
    # history starts on a Monday, that first morning comes before the template
    # is set up (its first run is the next Monday), so there's no count yet.
    def start_cycle_count
      return unless @template
      count = Counts::FromTemplate.call(@template) or return
      finish = count_lines(count, count.lines.order(:id).to_a, Time.current + 1_200)
      schedule(finish + 900) { Counts::Workflow.submit!(count: count.reload, actor: member(:clerk)) }
      schedule(time_on(workday_after(Date.current), 8.4, 8.9)) { complete_count(count) }
    end

    def count_lines(count, lines, from)
      lines.each do |count_line|
        from += @r.rand(45..150)
        schedule(from) { record_count(count, count_line) }
      end
      from
    end

    def record_count(count, count_line)
      item = @items[count_line.item_id]
      counted = on_hand(item, count_line.location, count_line.lot)
      counted = [ counted + [ -2, -1, -1, 1, 2 ].sample(random: @r), BigDecimal(0) ].max if @r.rand < 0.04
      Counts::RecordEntry.call(count:, actor: member(:clerk), client_uuid: next_key("count"), line: count_line, quantity: counted.to_s("F"), mode: "set")
    end

    def complete_count(count)
      count.reload
      Counts::Analysis.for(count).unresolved.each do |row|
        off = row.variance.nonzero?
        Counts::Workflow.resolve!(count:, actor: member(:lead), line: row.line, resolution: off ? "adjust" : "keep",
                                  note: off ? "Recounted; the count is right" : "Moved while it was being counted")
      end
      complete_keeping_what_was_used(count)
    end

    # Parts drawn after their line was counted can make a count's number more
    # than what's there now; the lead keeps the shelf's number for those lines.
    def complete_keeping_what_was_used(count, attempts: 20)
      Counts::Complete.call(count: count.reload, actor: member(:lead))
    rescue Counts::Error => e
      short = e.cause
      raise unless short.is_a?(Inventory::Ledger::InsufficientStock) && attempts.positive?
      count.lines.where(item: short.item, location: short.location).find_each do |line|
        Counts::Workflow.resolve!(count:, actor: member(:lead), line:, resolution: "keep", note: "Used since it was counted")
      end
      complete_keeping_what_was_used(count, attempts: attempts - 1)
    end

    # ---- what's under way today --------------------------------------------------------

    # Work that isn't finished, so every screen has something waiting on it:
    # spread over the hours before now, among the day's other work.
    def plan_work_in_progress(day)
      steps = [
        -> { spot_check },
        -> { %i[supplies cab filtration].find { |key| raise_po(key, limit: 14, submit: false, notes: "Monthly order, still being put together") } },
        -> { %i[fasteners electrical filtration bearings].find { |key| raise_po(key, limit: 4, place: false, notes: "Waiting on the vendor to confirm pricing before it's placed") } },
        -> { request_adjustment(decide: false) },
        -> { receive_part_of_an_order },
        -> { pm_kit(stage: :picking) },
        -> { raise_po(:engine, items: big_ticket(:engine), notes: "Spares for the SPC-3 overhaul") },
        -> { site_kit(stage: :ready) },
        -> { loco_kit },
        -> { request_adjustment(decide: false) }
      ]
      from = [ @zone.local(day.year, day.month, day.day, 0, 5), @real_now - 5.hours ].max
      to = @real_now - 600
      return if to <= from
      steps.each_with_index { |step, i| schedule(from + (to - from) * i / steps.size) { step.call } }
    end

    # An order on its way turns up short this morning; the rest is on backorder.
    def receive_part_of_an_order
      po = @org.purchase_orders.where(status: "ordered").order(:ordered_at).find { |o| o.lines.size > 1 }
      receive(po, partial: true) if po
    end

    # Expensive spares, enough to need the superintendent's approval.
    def big_ticket(key)
      candidates = @org.items.where(vendor: @vendors.fetch(key), serialized: false).where("cost > 1500").where.not(id: @on_order.to_a).order(:number).limit(8)
      candidates.map { |i| @items[i.id] }.each_with_object([]) { |item, picked| picked << item if picked.sum(&:cost) < 6_000 }
    end

    def loco_kit
      job = @jobs.find { |j| j[:spec][:key] == :loco && j[:record] } or return
      ids = stocked(job[:spec][:categories].flat_map { |f| @pools[f] }, 6, minimum: 2)
      create_kit("Traction motor change-out kit · Loco 44", job, nil, ids.map { |id| [ id, 1 ] })
    end

    # A count started this morning and half done.
    def spot_check
      shelf = @shelves[13 * 6 + 2]
      form = Counts::Create.new(organization: @org, actor: member(:lead), name: "Spot check: #{shelf.parent.name}, #{shelf.name} after the roof leak",
                                scope_kind: "locations", location_ids: [ shelf.id ], assignee_ids: [ member(:clerk).user_id ], due_on: Date.current + 2)
      form.save or raise "Count failed: #{form.errors.full_messages.to_sentence}"
      lines = form.count.lines.order(:id).to_a
      count_lines(form.count, lines.first(lines.size / 2), Time.current + 60)
    end
  end
end
