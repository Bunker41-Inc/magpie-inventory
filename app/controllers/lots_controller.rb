class LotsController < ApplicationController
  before_action :set_item
  before_action -> { authorize!("items.manage") }, except: :index

  def index
    @lots = @item.lots.ordered_fefo
    @quantities = @item.stock_levels.group(:lot_id).sum(:quantity)
  end

  def new = @lot = @item.lots.build
  def edit = @lot = @item.lots.find(params[:id])

  def create
    @lot = @item.lots.build(lot_params.merge(organization: current_organization))
    if @lot.save
      redirect_to item_lots_path(@item), notice: "Lot added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    @lot = @item.lots.find(params[:id])
    if @lot.update(lot_params)
      AuditEvent.record_changes("lot.updated", @lot)
      redirect_to item_lots_path(@item), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_item
    @item = current_organization.items.find(params[:item_id])
    raise ActiveRecord::RecordNotFound unless @item.track_lots?
  end

  def lot_params = params.expect(lot: %i[number expires_on notes])
end
