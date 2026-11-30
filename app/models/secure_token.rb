# Tokens are shown to the user once and stored only as SHA-256 digests.
module SecureToken
  module_function

  def generate(bytes = 32) = SecureRandom.urlsafe_base64(bytes)
  def digest(token) = OpenSSL::Digest::SHA256.hexdigest(token.to_s)
end
