module UsersHelper
  # A person's round mark: their profile photo, or their initials. Decorative
  # (the name is always next to it). Shown only for yourself and members of the
  # current organization, whose photos are served (AttachmentsController#visible?).
  # Pass size and (for initials) text size in class:, and the initials' colours in tone:.
  def user_avatar(user, class: "size-7 text-xs", tone: "bg-fill-strong text-ink")
    css = binding.local_variable_get(:class)
    if user.avatar.attached?
      image_tag attachment_path(user.avatar.attachment, variant: :icon), alt: "", class: "#{css} shrink-0 rounded-full object-cover bg-fill"
    else
      tag.span(user.initials, class: "#{css} #{tone} shrink-0 rounded-full font-semibold flex items-center justify-center", aria: { hidden: true })
    end
  end
end
