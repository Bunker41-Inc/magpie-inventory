namespace :inventory do
  desc "Rebuild balances from the movement ledger and report any mismatch (all organizations or ORG=slug)"
  task verify: :environment do
    scope = ENV["ORG"] ? Organization.where(slug: ENV["ORG"]) : Organization.all
    failures = 0
    scope.find_each do |org|
      report = Inventory::Verifier.new(org).run
      next if report.ok?
      failures += 1
      puts "#{org.slug}: #{report.problems.size} problem(s)"
      report.problems.first(20).each { |p| puts "  #{p.inspect}" }
    end
    puts failures.zero? ? "All ledgers consistent." : "#{failures} organization(s) with problems."
    exit(1) if failures.positive?
  end
end
