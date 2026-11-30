# Encrypted columns (TOTP secrets, webhook signing secrets) need Active Record
# encryption keys. Fail at boot in production rather than when someone first
# enables two-step verification. Skipped during the Docker asset build.
if Rails.env.production? && ENV["SECRET_KEY_BASE_DUMMY"].blank?
  encryption = Rails.application.config.active_record.encryption
  missing = %i[primary_key deterministic_key key_derivation_salt].select { |key| encryption.public_send(key).blank? }
  if missing.any?
    raise "Active Record encryption is not configured (missing #{missing.join(', ')}). " \
          "Run `bin/rails db:encryption:init` and set ACTIVE_RECORD_ENCRYPTION_* or credentials.active_record_encryption. See docs/DEPLOYMENT.md."
  end
end
