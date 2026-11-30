class CommentsController < ApplicationController
  def create
    commentable = find_commentable
    comment = current_organization.comments.build(commentable:, user: current_user, body: params.dig(:comment, :body))
    if comment.save
      Alerts::Notifier.mention(comment, comment.mentioned_users) if comment.mentioned_user_ids.any?
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: [
            turbo_stream.append("comments_#{commentable.class.name.underscore}_#{commentable.id}", partial: "comments/comment", locals: { comment: }),
            turbo_stream.replace("comment_form_#{commentable.class.name.underscore}_#{commentable.id}", partial: "comments/form", locals: { commentable: })
          ]
        end
        format.html { redirect_back fallback_location: dashboard_path, status: :see_other }
      end
    else
      redirect_back fallback_location: dashboard_path, alert: comment.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    comment = current_organization.comments.visible.find(params[:id])
    raise Authorization::NotAuthorized unless comment.user_id == current_user.id || can?("members.manage")
    comment.update!(deleted_at: Time.current)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove(helpers.dom_id(comment)) }
      format.html { redirect_back fallback_location: dashboard_path, status: :see_other }
    end
  end

  private

  # The commentable is resolved inside the current organization only.
  def find_commentable
    type = params.dig(:comment, :commentable_type).to_s
    raise ActiveRecord::RecordNotFound unless Comment::COMMENTABLE.include?(type)
    record = { "Item" => current_organization.items, "StockCount" => current_organization.stock_counts,
               "PurchaseOrder" => current_organization.purchase_orders, "PickList" => current_organization.pick_lists,
               "Job" => current_organization.jobs }.fetch(type).find(params.dig(:comment, :commentable_id))
    record
  end
end
