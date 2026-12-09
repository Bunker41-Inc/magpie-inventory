# Kits (ADR-034): items used together, set up once and taken out in one go on
# Use stock. Anyone who can change stock sees them; people who manage items
# set them up, and are offered the items often used together on the same job
# as a kit (Kits::Suggestions, ADR-080), filled in with their usual amounts.
class KitsController < ApplicationController
  SUGGESTIONS = 3

  before_action -> { authorize!("items.manage") }, except: :index
  before_action -> { authorize!("stock.adjust") unless can?("items.manage") }, only: :index
  before_action :set_kit, only: %i[edit update destroy]

  def index
    @kits = current_organization.kits.active.ordered.includes(lines: :item)
    @suggestions = can?("items.manage") ? Kits::Suggestions.new(current_organization).call.first(SUGGESTIONS) : []
  end

  # From a suggestion (?suggestion=12-34-56): its items and usual amounts, and a name to start from, to look over and save.
  def new
    @kit = current_organization.kits.build
    suggestion = Kits::Suggestions.new(current_organization).find(params[:suggestion]) if params[:suggestion].present?
    if suggestion
      @kit.name = unused_name(suggestion.name)
      suggestion.items.each { |item| @kit.lines.build(item:, quantity: suggestion.quantity(item)) }
    else
      @kit.lines.build
    end
  end

  def create
    @kit = current_organization.kits.build(kit_params)
    if @kit.save
      AuditEvent.record("kit.created", auditable: @kit, data: { name: @kit.name })
      redirect_to kits_path, notice: "#{@kit.name} saved.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    if @kit.update(kit_params)
      AuditEvent.record("kit.updated", auditable: @kit, data: { name: @kit.name })
      redirect_to kits_path, notice: "#{@kit.name} saved.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  # Archived, never deleted: stock used through it keeps its history.
  def destroy
    @kit.update!(archived_at: Time.current)
    AuditEvent.record("kit.archived", auditable: @kit, data: { name: @kit.name })
    redirect_to kits_path, notice: "#{@kit.name} removed.", status: :see_other
  end

  private

  def set_kit = @kit = current_organization.kits.active.find(params[:id])

  def unused_name(name)
    taken = current_organization.kits.active.pluck(Arel.sql("lower(name)")).to_set
    return name unless taken.include?(name.downcase)
    (2..).lazy.map { |n| "#{name.first(95)} (#{n})" }.find { |candidate| !taken.include?(candidate.downcase) }
  end

  def kit_params
    permitted = params.expect(kit: [ :name, :notes, { lines_attributes: [ [ :id, :item_id, :quantity, :_destroy ] ] } ])
    Array(permitted[:lines_attributes]&.values).each_with_index do |line, i|
      line[:position] = i
      line[:quantity] = Quantity.parse(line[:quantity].to_s)&.to_s("F") if line[:quantity].present?
      if line[:item_id].present? && !current_organization.items.active.exists?(id: line[:item_id])
        raise ActiveRecord::RecordNotFound
      end
    end
    permitted
  end
end
