module OrganizationsHelper
  # An organization's square mark: its logo, or its first letter when it has
  # none. Decorative (the name is always next to it). Logos sit on white in
  # both themes, since most are drawn for a light background. Pass size,
  # rounding and (for the letter) text size in class:.
  def organization_mark(organization, class: "size-7 rounded-lg text-xs")
    css = binding.local_variable_get(:class)
    if organization.logo.attached?
      image_tag attachment_path(organization.logo.attachment, variant: :icon), alt: "",
                class: "#{css} shrink-0 bg-white object-contain p-0.5 ring-1 ring-line"
    else
      tag.span(organization.name.first.upcase, class: "#{css} shrink-0 bg-ink text-canvas font-bold flex items-center justify-center",
                                               aria: { hidden: true })
    end
  end
end
