module UsersHelper
  # A person's round mark: their profile photo, or their initials. Decorative
  # (the name is always next to it). The photo shows only where it will be
  # served: your own, or a member of the current organization. Pass size and
  # (for initials) text size in class:, and the initials' colours in tone:.
  def user_avatar(user, class: "size-7 text-xs", tone: "bg-fill-strong text-ink")
    css = binding.local_variable_get(:class)
    if user.avatar.attached? && avatar_visible?(user)
      image_tag attachment_path(user.avatar.attachment, variant: :icon), alt: "", class: "#{css} shrink-0 rounded-full object-cover bg-fill"
    else
      tag.span(user.initials, class: "#{css} #{tone} shrink-0 rounded-full font-semibold flex items-center justify-center", aria: { hidden: true })
    end
  end

  private

  # Mirrors AttachmentsController#visible?, so a former member's comments
  # show initials rather than a broken image.
  def avatar_visible?(user)
    return true if user == current_user
    return false unless respond_to?(:current_organization) && current_organization
    (@organization_member_ids ||= current_organization.memberships.pluck(:user_id).to_set).include?(user.id)
  end
end
