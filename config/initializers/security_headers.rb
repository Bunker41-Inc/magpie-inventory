# Extra response headers on top of Rails' defaults (X-Frame-Options,
# X-Content-Type-Options, Referrer-Policy, X-Permitted-Cross-Domain-Policies).
Rails.application.config.action_dispatch.default_headers.merge!(
  # Camera only for this origin (barcode scanning); nothing else.
  "Permissions-Policy" => "camera=(self), microphone=(), geolocation=(), payment=(), usb=(), interest-cohort=()",
  "Cross-Origin-Opener-Policy" => "same-origin",
  "Referrer-Policy" => "strict-origin-when-cross-origin"
)
