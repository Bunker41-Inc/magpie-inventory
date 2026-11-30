require "test_helper"

# Static guards for two architecture rules that tests of behaviour can miss:
#   1. Only Inventory::Ledger writes stock (levels, movements, transactions,
#      items.quantity_on_hand).
#   2. Controllers and channels never look up tenant-owned records without
#      going through the current organization.
class ArchitectureTest < ActiveSupport::TestCase
  LEDGER = "app/models/inventory/ledger.rb".freeze
  STOCK_WRITE = /
    \b(?:StockLevel|StockMovement|StockTransaction)\.(?:create(?!d)|insert|upsert|update(?!d)|delete(?!d)|destroy(?!ed)|new)
    | \bstock_(?:levels|movements|transactions)\.(?:create(?!d)|insert|upsert|update(?!d)|delete(?!d)|destroy(?!ed)|new|build) # created_at is a read
    | \b(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+stock_(?:levels|movements|transactions)\b
    | \.update(?:_column|_columns|_all)?\(\s*quantity_on_hand
    | \bquantity_on_hand\s*=[^=]
  /xi

  test "only the ledger writes stock" do
    offenders = ruby_files("app", "lib").reject { |path| path == LEDGER }.flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        "#{path}:#{index + 1}: #{line.strip}" if line.match?(STOCK_WRITE) && !line.strip.start_with?("#")
      end
    end
    assert_empty offenders, "Stock must be changed through Inventory::Ledger.post!:\n#{offenders.join("\n")}"
  end

  test "controllers and channels scope tenant lookups through the organization" do
    models = tenant_models.join("|")
    bare_find = /\b(?:#{models})\.(?:find|find_by|find_by!|find_sole_by|find_each|all|first|last|take|pluck|count)\b/
    bare_where = /\b(?:#{models})\.where\(/
    offenders = ruby_files("app/controllers", "app/channels").flat_map do |path|
      File.readlines(path).each_with_index.filter_map do |line, index|
        next if line.strip.start_with?("#")
        # A `where` is acceptable when it names the organization or is a
        # subquery (`.select(`) of an already scoped relation on the same line.
        unscoped_where = line.match?(bare_where) && !line.match?(/organization|\.select\(/)
        "#{path}:#{index + 1}: #{line.strip}" if line.match?(bare_find) || unscoped_where
      end
    end
    assert_empty offenders, "Look tenant records up through current_organization:\n#{offenders.join("\n")}"
  end

  # Conditionally rendered partials (e.g. custom fields) may not be exercised
  # by request tests; compiling every template catches syntax errors anyway.
  test "every ERB template compiles" do
    offenders = Dir[Rails.root.join("app/views/**/*.erb")].filter_map do |path|
      code = ActionView::Template::Handlers::ERB::Erubi.new(File.read(path), escape: true, trim: true).src
      errors = Prism.parse("def __template; #{code}; end").errors
      "#{Pathname(path).relative_path_from(Rails.root)}: #{errors.first.message}" if errors.any?
    end
    assert_empty offenders, offenders.join("\n")
  end

  private

  def ruby_files(*dirs)
    dirs.flat_map { |dir| Dir[Rails.root.join(dir, "**/*.rb")] }.map { |p| Pathname(p).relative_path_from(Rails.root).to_s }.sort
  end

  def tenant_models
    Dir[Rails.root.join("app/models/**/*.rb")].select { |p| File.read(p).include?("include TenantScoped") }
      .map { |p| File.basename(p, ".rb").camelize }
  end
end
