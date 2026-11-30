module Items
  # Products with sizes, colours or other options (ADR-034): makes the group
  # and one ordinary item per combination, sharing the details given once,
  # and adds combinations when a new size or colour arrives. Names read
  # "Tee – Black / M"; SKUs, when a base is given, "TEE-BLACK-M".
  class Variants
    include ActiveModel::Model

    SEPARATOR = " – ".freeze

    attr_accessor :organization, :actor, :name, :sku_base, :options, :shared
    attr_reader :group, :created

    # options: [{ "name" => "Size", "values" => "S, M, L" }, …]
    def self.parse_values(text) = text.to_s.split(/[,\n;]/).map(&:strip).compact_blank.uniq(&:downcase)

    def save
      @created = []
      names = cleaned_options.map(&:first)
      lists = cleaned_options.map(&:last)
      errors.add(:name, "can't be blank") if name.blank?
      errors.add(:base, "Add at least one option, like Size: S, M, L") if lists.empty?
      errors.add(:base, "Each option needs a name and at least one value") if cleaned_options.any? { |n, v| n.blank? || v.empty? }
      combinations = lists.empty? ? [] : lists.first.product(*lists.drop(1))
      errors.add(:base, "That makes #{combinations.size} items; up to #{ItemGroup::MAX_VARIANTS} at once") if combinations.size > ItemGroup::MAX_VARIANTS
      return false if errors.any?

      ActiveRecord::Base.transaction do
        @group = organization.item_groups.create!(name: name.strip, option_names: names)
        combinations.each { |values| @created << create_variant(@group, values, shared.to_h, sku_base) }
      end
      true
    rescue ActiveRecord::RecordInvalid => e
      errors.add(:base, e.record.errors.full_messages.to_sentence)
      false
    end

    # New values for one option: every combination with the other options'
    # existing values, copying details from the first variant.
    def self.add_values(group:, option:, values:, actor:)
      raise ArgumentError, "Unknown option" unless group.option_names.include?(option)
      template = group.active_items.first or raise ArgumentError, "No variants to copy"
      fresh = values.reject { |v| group.values_for(option).any? { |e| e.casecmp?(v) } }
      lists = group.option_names.map { |o| o == option ? fresh : group.values_for(o) }
      combos = fresh.empty? ? [] : lists.first.product(*lists.drop(1))
      raise ArgumentError, "That would make more than #{ItemGroup::MAX_VARIANTS} variants" if group.active_items.size + combos.size > ItemGroup::MAX_VARIANTS
      base = sku_base_of(template)
      shared = template.attributes.slice(*%w[folder_id category_id unit_id vendor_id cost price item_type min_quantity reorder_quantity description])
      runner = new(organization: group.organization, actor:)
      ActiveRecord::Base.transaction { combos.map { |vals| runner.create_variant(group, vals, shared, base) } }
    end

    def self.sku_suffix(values) = values.map { |v| v.upcase.gsub(/[^A-Z0-9]/, "").first(6) }.join("-")

    def self.sku_base_of(item)
      return nil if item.sku.blank?
      suffix = "-#{sku_suffix(item.item_group.option_names.map { |o| item.variant_options[o].to_s })}"
      item.sku.end_with?(suffix) ? item.sku.delete_suffix(suffix) : nil
    end

    def create_variant(group, values, shared, base)
      options = group.option_names.zip(values).to_h
      organization.items.create!(shared.symbolize_keys.merge(
        name: "#{group.name}#{SEPARATOR}#{values.join(' / ')}".first(190),
        sku: (base.present? ? "#{base.strip}-#{self.class.sku_suffix(values)}".first(64) : nil),
        item_group: group, variant_options: options, created_by: actor&.user
      ))
    end

    private

    def cleaned_options
      @cleaned_options ||= Array(options).filter_map do |o|
        o = o.to_h.stringify_keys
        next if o["name"].to_s.strip.empty? && o["values"].to_s.strip.empty?
        [ o["name"].to_s.strip.first(30), self.class.parse_values(o["values"]).map { |v| v.first(40) } ]
      end
    end
  end
end
