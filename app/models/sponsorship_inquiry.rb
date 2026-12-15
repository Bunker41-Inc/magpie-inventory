# What an organization sends with the form on /sponsors (ADR-097), checked before it's emailed to the support address.
# Not stored: the email is the record, as with Send feedback (Feedback).
class SponsorshipInquiry
  include ActiveModel::Model
  include ActiveModel::Attributes
  include ActiveModel::Validations::Callbacks

  MESSAGE_LENGTH = 5000

  attribute :name, :string
  attribute :organization, :string
  attribute :email, :string
  attribute :job_title, :string
  attribute :website, :string
  attribute :level, :string
  attribute :interests, default: -> { [] }
  attribute :message, :string

  before_validation :tidy

  # In the form's order, so the list of errors above it reads the same way.
  validates :name, presence: true, length: { maximum: 100 }
  validates :job_title, length: { maximum: 100 }
  validates :organization, presence: true, length: { maximum: 150 }
  validates :website, length: { maximum: 200 }
  validate :website_is_a_web_address
  validates :email, presence: true, length: { maximum: 254 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "doesn't look like an email address" }, allow_blank: true
  validates :level, inclusion: { in: Sponsorship::LEVELS.keys, message: "needs choosing (\"Not sure yet\" is fine)" }
  validates :message, length: { maximum: MESSAGE_LENGTH }

  def self.human_attribute_name(attribute, options = {})
    { "name" => "Your name", "organization" => "Company or organization", "email" => "Work email", "job_title" => "Job title",
      "website" => "Company website", "level" => "Sponsorship level", "interests" => "Interests", "message" => "Message" }
      .fetch(attribute.to_s) { super }
  end

  def level_name = Sponsorship::LEVELS[level]
  def interest_names = interests.filter_map { |key| Sponsorship::INTERESTS[key] }

  private

  # Spaces trimmed and runs of them (newlines included) made one, except in the message; interests only from the list.
  def tidy
    %i[name organization email job_title website].each { |field| public_send(:"#{field}=", public_send(field).to_s.squish.presence) }
    self.message = message.to_s.strip.presence
    self.interests = Array(interests).map(&:to_s) & Sponsorship::INTERESTS.keys
  end

  # A web address, with "https://" added when it was left off. One that isn't stays as it was typed, to correct.
  def website_is_a_web_address
    return if website.blank?
    address = website.match?(%r{\Ahttps?://}i) ? website : "https://#{website}"
    uri = URI.parse(address)
    return self.website = address if uri.is_a?(URI::HTTP) && uri.host.to_s.include?(".") && !uri.userinfo
    errors.add(:website, "isn't a web address (like example.com)")
  rescue URI::InvalidURIError
    errors.add(:website, "isn't a web address (like example.com)")
  end
end
