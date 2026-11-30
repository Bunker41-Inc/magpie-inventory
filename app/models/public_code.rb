# Random, human-friendly identifiers printed on labels. Crockford base32 minus
# I, L, O, U so the prefixes "I" (item) and "L" (location) never collide with
# the random part and codes survive being read aloud or typed.
module PublicCode
  ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ".chars.freeze
  LENGTH = 9

  module_function

  def generate(prefix)
    prefix + Array.new(LENGTH) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join
  end

  def normalize(value)
    value.to_s.strip.upcase.tr("O", "0")
  end
end
