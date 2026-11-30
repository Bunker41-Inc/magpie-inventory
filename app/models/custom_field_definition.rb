class CustomFieldDefinition < ApplicationRecord
  include TenantScoped
  include Archivable

  TYPES = {
    "text" => "Short text", "long_text" => "Long text", "number" => "Number", "date" => "Date",
    "checkbox" => "Checkbox", "dropdown" => "Dropdown", "url" => "Web link", "phone" => "Phone number",
    "email" => "Email"
  }.freeze

  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :field_type, inclusion: { in: TYPES.keys }
  validate :dropdown_has_options

  before_validation { self.options = Array(options).map { |o| o.to_s.strip }.compact_blank.uniq }
  # A checkbox always has an answer (unticked is "no"), so it's never required.
  before_validation { self.required = false if field_type == "checkbox" }

  scope :ordered, -> { order(:position, :name) }

  def key = id.to_s
  def type_label = TYPES[field_type]

  # Casts raw form input to the stored JSON representation (or nil).
  def cast(raw)
    return nil if raw.nil? || (raw.respond_to?(:empty?) && raw.empty?)
    case field_type
    when "number" then BigDecimal(raw.to_s.strip).to_s("F") rescue raw.to_s
    when "checkbox" then ActiveModel::Type::Boolean.new.cast(raw)
    when "date" then (Date.iso8601(raw.to_s) rescue raw.to_s).to_s
    else raw.to_s.strip.presence
    end
  end

  # Returns an error message or nil.
  def error_for(value)
    return (required? ? "is required" : nil) if value.nil? || value == "" || value == false && field_type != "checkbox"
    case field_type
    when "number" then "must be a number" unless value.to_s.match?(/\A-?\d+(\.\d+)?\z/)
    when "date" then "must be a date" unless (Date.iso8601(value.to_s) rescue nil)
    when "dropdown" then "must be one of the options" unless options.include?(value.to_s)
    when "url" then "must start with http:// or https://" unless value.to_s.match?(%r{\Ahttps?://\S+\z}i)
    when "email" then "must be an email address" unless value.to_s.match?(URI::MailTo::EMAIL_REGEXP)
    when "text" then "is too long" if value.to_s.length > 255
    when "long_text" then "is too long" if value.to_s.length > 5000
    when "phone" then "must be a phone number" unless value.to_s.match?(/\A[+\d][\d\s().\-]{3,30}\z/)
    end
  end

  private

  def dropdown_has_options
    errors.add(:options, "need at least one choice") if field_type == "dropdown" && options.empty?
  end
end
