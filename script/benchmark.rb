# Performance benchmark. Run in development:
#   bin/rails runner script/benchmark.rb            # 100k items (default)
#   ITEMS=20000 bin/rails runner script/benchmark.rb
#
# Seeds a separate "Benchmark Co" organization with consistent ledger data
# (bulk inserted), then times the hot paths. Results are printed and written
# to tmp/benchmark.txt.
require "benchmark"

abort "Run in development only" unless Rails.env.development?
N = ENV.fetch("ITEMS", 100_000).to_i
results = []
log = ->(label, seconds, extra = nil) { line = format("%-48s %8.1f ms %s", label, seconds * 1000, extra); puts line; results << line }

user = User.find_by(email: "bench@example.com") || User.create!(name: "Bench", email: "bench@example.com", password: "benchmark password", confirmed_at: Time.current)
org = Organization.find_by(slug: "benchmark-co")
if org.nil? || org.items.count < N
  org&.purge!
  org = Organizations::Setup.call(user:, name: "Benchmark Co", use_case: "warehouse", starter: false)
  org.update!(slug: "benchmark-co")
  t = Benchmark.realtime do
    warehouses = 5.times.map { |w| org.locations.create!(name: "Warehouse #{w + 1}", kind: "warehouse") }
    bins = warehouses.flat_map { |w| 20.times.map { |b| org.locations.create!(name: "Bin #{b + 1}", kind: "bin", parent: w) } }
    groups = 10.times.map { |c| org.categories.create!(name: "Category #{c + 1}") }
    categories = 50.times.map { |c| org.categories.create!(name: "Subcategory #{c + 1}", parent: groups[c % 10]) }
    now = Time.current
    words = %w[bolt screw washer cable drill bit glove valve pipe fitting hose filter bearing belt pump motor switch relay fuse lamp]
    N.times.each_slice(5000) do |slice|
      rows = slice.map do |i|
        { organization_id: org.id, number: i + 1, code: PublicCode.generate("I"), name: "#{words[i % 20].capitalize} #{words[(i / 20) % 20]} #{i}",
          sku: "SKU-#{i.to_s.rjust(7, '0')}", category_id: categories[i % 50].id, cost: (i % 500) / 10.0 + 1,
          min_quantity: (i % 7 == 0 ? 20 : nil), item_type: "consumable", quantity_on_hand: 0, custom_fields: {}, created_at: now, updated_at: now }
      end
      Item.insert_all!(rows)
    end
    NumberSequence.where(organization: org, key: "item").update_all(last_value: N) || NumberSequence.create!(organization: org, key: "item", last_value: N)
    txn = StockTransaction.create!(organization: org, kind: "import", idempotency_key: "bench-seed", request_fingerprint: "seed", user:, occurred_at: now, created_at: now)
    org.items.pluck(:id).each_slice(5000).with_index do |ids, batch|
      levels = []
      movements = []
      ids.each_with_index do |item_id, j|
        n = (batch * 5000 + j) % 3 == 0 ? 2 : 1
        bins.sample(n).each do |bin|
          qty = rand(1..200)
          levels << { organization_id: org.id, item_id:, location_id: bin.id, quantity: qty, created_at: now, updated_at: now }
          movements << { organization_id: org.id, stock_transaction_id: txn.id, item_id:, location_id: bin.id, reason: "import", quantity_delta: qty, quantity_after: qty, created_at: now }
        end
      end
      StockLevel.insert_all!(levels)
      StockMovement.insert_all!(movements)
    end
    ActiveRecord::Base.connection.execute(<<~SQL)
      UPDATE items SET quantity_on_hand = s.total FROM (SELECT item_id, SUM(quantity) total FROM stock_levels WHERE organization_id = #{org.id} GROUP BY item_id) s
      WHERE items.id = s.item_id AND items.organization_id = #{org.id}
    SQL
    ActiveRecord::Base.connection.execute("ANALYZE items; ANALYZE stock_levels; ANALYZE stock_movements;")
  end
  log.("seed #{N} items", t)
end

membership = user.membership_for(org)
Current.organization = org
Current.membership = membership
levels = org.stock_levels.count
log.("dataset", 0, "#{org.items.count} items, #{levels} stock levels, #{org.stock_movements.count} movements")

def time(n = 5)
  yield # warm up
  samples = Array.new(n) { Benchmark.realtime { yield } }
  samples.sort[n / 2] # median
end

log.("items list page 1 (50, by name)", time { org.items.active.includes(:unit, :category).order(:name, :id).limit(51).to_a })
log.("items list page 200 (offset 10k)", time { org.items.active.order(:name, :id).offset(10_000).limit(51).to_a })
log.("search 'drill bit' (full text + trigram)", time { org.items.active.search("drill bit").order(:name).limit(30).to_a })
log.("search exact SKU", time { org.items.active.search("SKU-0054321").limit(30).to_a })
log.("search barcode/code lookup (resolver)", time { Barcodes::Resolver.call(organization: org, membership:, value: org.items.last.code) })
log.("filter category + low stock", time { org.items.active.in_category_tree(org.categories.first).low_stock.order(:name).limit(51).to_a })
log.("dashboard stats", time { [ org.items.active.count, org.items.active.low_stock.count, org.items.active.where.not(cost: nil).sum("quantity_on_hand * cost") ] }, "")
log.("item page stock levels", time { org.items.first.stock_levels.includes(:location).where.not(quantity: 0).to_a })
log.("location contents (warehouse subtree, 100)", time { StockLevel.where(organization: org, location_id: org.locations.first.subtree.select(:id)).nonzero.joins(:item).order("items.name").limit(101).to_a })
log.("valuation report (all)", time(3) { Reports::Valuation.new(organization: org, membership:).rows })
log.("low stock report (first 100)", time(3) { Reports::LowStock.new(organization: org, membership:).rows(limit: 100) })

item = org.items.first
loc = org.locations.find_by(name: "Bin 1")
seq = Benchmark.realtime do
  200.times { |i| Inventory::Ledger.post!(organization: org, actor: membership, kind: "adjustment", idempotency_key: "bench-#{SecureRandom.hex(6)}", lines: [ Inventory::Ledger::Line.new(item:, location: loc, quantity: 1, reason: "receipt") ]) }
end
log.("ledger post (sequential, avg of 200)", seq / 200)

threads = 8
per_thread = 50
conc = Benchmark.realtime do
  threads.times.map do |t|
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        m = Membership.find(membership.id)
        items = org.items.offset(t * 100).limit(per_thread).to_a
        items.each { |it| Inventory::Ledger.post!(organization: org, actor: m, kind: "adjustment", idempotency_key: "bench-c-#{SecureRandom.hex(6)}", lines: [ Inventory::Ledger::Line.new(item: it, location: loc, quantity: 1, reason: "receipt") ]) }
      end
    end
  end.each(&:join)
end
log.("ledger throughput (#{threads} threads)", conc, "→ #{(threads * per_thread / conc).round} posts/s")

count = nil
start = Benchmark.realtime do
  form = Counts::Create.new(organization: org, actor: membership, scope_kind: "locations", location_ids: [ org.locations.find_by(name: "Warehouse 1").id ], start_now: true)
  form.save or raise form.errors.full_messages.inspect
  count = form.count
end
log.("start count (#{count.lines_count} lines)", start)
line = count.lines.first
log.("record count entry", time(20) { Counts::RecordEntry.call(count:, actor: membership, client_uuid: SecureRandom.uuid, line:, quantity: 1) })
Counts::Workflow.submit!(count:, actor: membership)
log.("count review analysis (all lines)", time(3) { Counts::Analysis.for(count.reload).rows.size })
Counts::Workflow.void!(count:, actor: membership, reason: "benchmark")

verify = Benchmark.realtime { @report = Inventory::Verifier.new(org).run }
log.("ledger verifier (full org)", verify, @report.ok? ? "consistent" : "PROBLEMS: #{@report.problems.size}")

File.write(Rails.root.join("tmp/benchmark.txt"), "#{Time.current.iso8601} · PostgreSQL #{ActiveRecord::Base.connection.select_value('SHOW server_version')} · local dev machine\n" + results.join("\n") + "\n")
