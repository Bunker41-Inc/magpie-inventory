# What someone writes in "Send feedback" (ADR-037), checked before it's
# emailed to the support address. Not stored: the email is the record.
class Feedback
  include ActiveModel::Model
  include ActiveModel::Attributes

  MAX_LENGTH = 5000

  attribute :message, :string
  attribute :page, :string

  validate do
    if message.to_s.strip.empty?
      errors.add(:message, "is empty. Write what's working, what isn't, or what you'd like.")
    elsif message.length > MAX_LENGTH
      errors.add(:message, "is too long (at most #{MAX_LENGTH} characters). Email #{Brand.support_email} for more.")
    end
  end
end
