# Time-based one-time passwords (RFC 6238) via ROTP, plus single-use backup
# codes stored as digests. A code can't be reused within its time step.
module TwoFactor
  ISSUER = -> { Brand.name }
  BACKUP_CODES = 10

  module_function

  def new_secret = ROTP::Base32.random

  def provisioning_uri(user, secret) = ROTP::TOTP.new(secret, issuer: ISSUER.call).provisioning_uri(user.email)

  def qr_svg(user, secret) = Barcodes::Qr.svg(provisioning_uri(user, secret), size: 180)

  # Returns true and records the step when the code is valid and unused.
  def verify!(user, code)
    code = code.to_s.gsub(/\s+/, "")
    return verify_backup_code!(user, code) unless code.match?(/\A\d{6}\z/)
    totp = ROTP::TOTP.new(user.otp_secret, issuer: ISSUER.call)
    timestamp = totp.verify(code, drift_behind: 30, drift_ahead: 30, after: user.otp_last_used_step&.*(30))
    return false unless timestamp
    user.update_columns(otp_last_used_step: timestamp / 30)
    true
  end

  def verify_setup(secret, code) = ROTP::TOTP.new(secret).verify(code.to_s.gsub(/\s+/, ""), drift_behind: 30, drift_ahead: 30).present?

  def generate_backup_codes!(user)
    codes = Array.new(BACKUP_CODES) { SecureRandom.alphanumeric(10).downcase.scan(/.{5}/).join("-") }
    user.update_columns(otp_backup_code_digests: codes.map { |c| SecureToken.digest(c) })
    codes
  end

  def verify_backup_code!(user, code)
    digest = SecureToken.digest(code.downcase)
    return false unless user.otp_backup_code_digests.include?(digest)
    user.update_columns(otp_backup_code_digests: user.otp_backup_code_digests - [ digest ])
    AuditEvent.record("user.backup_code_used", organization: nil, user:)
    true
  end
end
