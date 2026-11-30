class FoldersController < ApplicationController
  before_action -> { authorize!("items.manage") }, except: :show
  before_action :set_folder, only: %i[show edit update destroy]

  def show = redirect_to(items_path(folder: @folder.id))

  def new
    @folder = current_organization.folders.build(parent_id: params[:parent_id])
  end

  def create
    @folder = current_organization.folders.build(folder_params)
    if @folder.save
      AuditEvent.record("folder.created", auditable: @folder, data: { name: @folder.name })
      redirect_to items_path(folder: @folder.id), notice: "Folder created.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    new_parent_id = folder_params[:parent_id].presence&.to_i
    @folder.assign_attributes(folder_params.except(:parent_id))
    if @folder.save && (new_parent_id == @folder.parent_id || move_folder(new_parent_id))
      redirect_to items_path(folder: @folder.id), notice: "Saved.", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @folder.items.exists? || @folder.children.exists?
      redirect_to items_path(folder: @folder.id), alert: "Move the items and folders out of this folder before deleting it.", status: :see_other
    else
      parent_id = @folder.parent_id
      @folder.destroy!
      redirect_to items_path(folder: parent_id), notice: "Folder deleted.", status: :see_other
    end
  end

  private

  def move_folder(parent_id)
    @folder.move_to!(parent_id && current_organization.folders.find(parent_id))
    true
  rescue ActiveRecord::RecordInvalid
    false
  end

  def set_folder
    @folder = current_organization.folders.find(params[:id])
  end

  def folder_params
    params.expect(folder: %i[name parent_id])
  end
end
