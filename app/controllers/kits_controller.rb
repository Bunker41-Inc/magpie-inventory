# Kits (ADR-034): items used together, set up once and taken out in one go on
# Use stock. Anyone who can change stock sees them; people who manage items
# set them up.
class KitsController < ApplicationController
  before_action -> { authorize!("items.manage") }, except: :index
  before_action -> { authorize!("stock.adjust") unless can?("items.manage") }, only: :index
  before_action :set_kit, only: %i[edit update destroy]

  def index
    @kits = current_organization.kits.active.ordered.includes(lines: :item)
  end

  def new
    @kit = current_organization.kits.build
    @kit.lines.build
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
