class CategoriesController < ApplicationController
  before_action -> { authorize!("items.manage") }, except: :show
  before_action :set_category, only: %i[show edit update destroy]

  def show = redirect_to(items_path(category: @category.id))

  def new
    @category = current_organization.categories.build(parent_id: params[:parent_id])
  end

  def create
    @category = current_organization.categories.build(category_params)
    if @category.save
      AuditEvent.record("category.created", auditable: @category, data: { name: @category.name })
      redirect_to items_path(category: @category.id), notice: "Category created.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    new_parent_id = category_params[:parent_id].presence&.to_i
    @category.assign_attributes(category_params.except(:parent_id))
    if @category.save && (new_parent_id == @category.parent_id || move_category(new_parent_id))
      redirect_to items_path(category: @category.id), notice: "Saved.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @category.items.exists? || @category.children.exists?
      redirect_to items_path(category: @category.id), alert: "Move the items and categories out of this category before deleting it.", status: :see_other
    else
      parent_id = @category.parent_id
      @category.destroy!
      redirect_to items_path(category: parent_id), notice: "Category deleted.", status: :see_other
    end
  end

  private

  def move_category(parent_id)
    @category.move_to!(parent_id && current_organization.categories.find(parent_id))
    true
  rescue ActiveRecord::RecordInvalid
    false
  end

  def set_category
    @category = current_organization.categories.find(params[:id])
  end

  def category_params
    params.expect(category: %i[name parent_id])
  end
end
