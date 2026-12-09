module Kits
  # "Make a kit?" (ADR-080): items often used together on the same job, read from the ledger. A job is one job
  # reference on one day (the organization's): a technician logs the parts for RO 4512 as they go, so the uses with that
  # reference that day are what the job took. Over the last DAYS days, two items that went on at least MIN_JOBS of the
  # same jobs start a group, and the group takes in whichever item went on the most jobs with all of it, while that's
  # still MIN_JOBS, up to MAX_ITEMS. Each item's amount is the most common it took on those jobs. Not offered: what an
  # active kit already has, what someone said isn't a kit (KitSuggestionDismissal, and any few of those items), and
  # serial-numbered or archived items, which a kit can't take. Uses that were undone don't count.
  class Suggestions
    DAYS = 90
    MIN_JOBS = 3
    MAX_ITEMS = 8

    Suggestion = Data.define(:items, :quantities, :jobs) do
      def item_ids = items.map(&:id).sort
      def key = item_ids.join("-")
      def size = items.size
      def quantity(item) = quantities.fetch(item.id)
      def include?(item) = item_ids.include?(item.id)

      # A name to start the kit with: the items' names, or the first and how many more when that's long.
      def name
        names = items.map(&:name)
        whole = names.to_sentence(last_word_connector: " and ")
        (whole.length <= 60 ? whole : "#{names.first} and #{names.size - 1} more").first(100)
      end
    end

    def self.parse_key(key) = key.to_s.split("-").map(&:to_i).select(&:positive?).uniq.sort

    def initialize(organization)
      @org = organization
    end

    # The suggestions, those on the most jobs first.
    def call
      @call ||= build
    end

    def find(key)
      ids = self.class.parse_key(key)
      call.find { |suggestion| suggestion.item_ids == ids }
    end

    # The one an item just used belongs to, if any (the Use screen offers it).
    def for_item(item) = call.find { |suggestion| suggestion.include?(item) }

    private

    def build
      jobs = job_items
      return [] if jobs.empty?
      counts = Hash.new(0)
      jobs.each { |job| job.each_key { |id| counts[id] += 1 } }
      frequent = counts.select { |_, n| n >= MIN_JOBS }.keys.to_set
      jobs = jobs.map { |job| job.select { |id, _| frequent.include?(id) } }.select { |job| job.size >= 2 }
      pairs = Hash.new(0)
      jobs.each { |job| job.keys.sort.combination(2) { |pair| pairs[pair] += 1 } }
      strong = pairs.select { |_, n| n >= MIN_JOBS }
      groups = []
      strong.sort_by { |pair, n| [ -n, pair ] }.each do |pair, _|
        next if groups.any? { |group| (pair - group).empty? }
        groups << grow(pair, frequent, strong, jobs)
      end
      suggestions(groups, jobs)
    end

    # Adds the item that went on the most jobs with all of the group, while that's MIN_JOBS or more.
    def grow(group, frequent, strong, jobs)
      group = group.dup
      while group.size < MAX_ITEMS
        candidates = frequent.reject { |id| group.include?(id) || group.any? { |member| !strong.key?([ member, id ].sort) } }
        best = candidates.map { |id| [ id, together(jobs, group + [ id ]).size ] }.select { |_, n| n >= MIN_JOBS }.max_by { |id, n| [ n, -id ] }
        break unless best
        group << best.first
      end
      group.sort
    end

    def together(jobs, ids) = jobs.select { |job| ids.all? { |id| job.key?(id) } }

    def suggestions(groups, jobs)
      kits = @org.kits.active.includes(:lines).map { |kit| kit.lines.map(&:item_id).to_set }
      said_no = @org.kit_suggestion_dismissals.pluck(:item_ids).map(&:to_set)
      groups = groups.uniq.reject do |group|
        set = group.to_set
        kits.any? { |kit| set.subset?(kit) } || said_no.any? { |no| set.subset?(no) } || groups.any? { |other| other != group && set.proper_subset?(other.to_set) }
      end
      items = @org.items.where(id: groups.flatten.uniq).index_by(&:id)
      groups.map do |group|
        on = together(jobs, group)
        often = group.index_with { |id| on.count { |job| job.key?(id) } }
        Suggestion.new(items: group.sort_by { |id| [ -often[id], items[id].name.downcase, id ] }.map { |id| items[id] },
                       quantities: group.index_with { |id| StockHabits.most_common(on.map { |job| job[id] }) }, jobs: on.size)
      end.sort_by { |suggestion| [ -suggestion.jobs, -suggestion.size, suggestion.key ] }
    end

    # Each job's items and how much of each it took ({ item_id => amount }), the latest first; only items a kit can take.
    def job_items
      zone = ActiveRecord::Base.connection.quote(@org.zone.tzinfo.name)
      job = "lower(stock_transactions.job_reference)"
      day = "(stock_movements.created_at AT TIME ZONE 'UTC' AT TIME ZONE #{zone})::date"
      reversed = StockTransaction.where(organization_id: @org.id).where.not(reversal_of_id: nil).select(:reversal_of_id)
      kit_items = @org.items.active.where(serialized: false).select(:id)
      rows = StockMovement.joins(:stock_transaction)
                          .where(organization_id: @org.id, reason: "usage", created_at: DAYS.days.ago.., item_id: kit_items)
                          .where("stock_movements.quantity_delta < 0").where.not(stock_transactions: { job_reference: nil })
                          .where.not(stock_transaction_id: reversed)
                          .group(Arel.sql(job), Arel.sql(day), :item_id).order(Arel.sql("#{day} DESC"), Arel.sql(job))
                          .pluck(Arel.sql(job), Arel.sql(day), :item_id, Arel.sql("SUM(-stock_movements.quantity_delta)"))
      rows.group_by { |reference, date, _, _| [ reference, date ] }.values
          .map { |list| list.to_h { |_, _, item_id, amount| [ item_id, amount.to_d ] } }.select { |items| items.size >= 2 }
    end
  end
end
