class PeopleController < ApplicationController
  requires_feature :checkouts
  before_action -> { authorize!("checkouts.manage") }, except: %i[index show]
  before_action :set_person, only: %i[show edit update destroy]

  def index
    @people = current_organization.people.active.ordered
    @open_counts = current_organization.checkouts.open.group(:person_id).count
  end

  def show
    @open = @person.checkouts.open.includes(:item).recent
    @history = @person.checkouts.where.not(status: %w[out partially_returned]).includes(:item).recent.limit(50)
  end

  def new = @person = current_organization.people.build
  def edit; end

  def create
    @person = current_organization.people.build(person_params)
    if @person.save
      redirect_to params[:return_to].presence_in([ new_checkout_path ]) || person_path(@person), notice: "#{@person.name} added."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @person.update(person_params)
      redirect_to person_path(@person), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @person.open_checkouts.exists?
      redirect_to person_path(@person), alert: "#{@person.name} still has items checked out.", status: :see_other
    else
      @person.archive!
      redirect_to people_path, notice: "Archived.", status: :see_other
    end
  end

  private

  def set_person = @person = current_organization.people.find(params[:id])
  def person_params = params.expect(person: %i[name email phone notes])
end
