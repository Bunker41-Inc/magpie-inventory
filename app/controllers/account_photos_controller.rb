# Your profile photo: upload or replace it, or remove it.
class AccountPhotosController < ApplicationController
  not_in_demo # ADR-035: shared logins
  def update
    file = params[:avatar]
    return redirect_to(account_path, alert: "Choose an image to upload.", status: :see_other) if file.blank?

    user = current_user
    replacing = user.avatar.attached?
    # attach saves the user; when the image fails validation it saves nothing
    # and the current photo stays.
    if user.avatar.attach(file)
      redirect_to account_path, notice: replacing ? "Photo replaced." : "Photo added.", status: :see_other
    else
      redirect_to account_path, alert: user.errors.full_messages_for(:avatar).to_sentence.presence ||
                                       user.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    current_user.avatar.purge_later
    redirect_to account_path, notice: "Photo removed.", status: :see_other
  end
end
