# Fields with validation errors get aria-invalid="true" (announced by screen
# readers, styled with a red border) instead of Rails' default wrapper <div>,
# which carries no meaning and breaks flex layouts. The error text itself is
# in each form's error summary.
ActionView::Base.field_error_proc = proc do |html_tag, _instance|
  if html_tag.match?(/\A<(input|select|textarea)\b/) && !html_tag.include?('type="hidden"')
    html_tag.sub(/\A<(input|select|textarea)\b/, '<\\1 aria-invalid="true"').html_safe # rubocop:disable Rails/OutputSafety -- adds a constant attribute to already-safe HTML
  else
    html_tag
  end
end
