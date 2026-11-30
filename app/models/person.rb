# Someone who can hold equipment — a team member or an outside contact.
class Person < ApplicationRecord
  include TenantScoped
  include Archivable

  belongs_to :user, optional: true
  has_many :checkouts, dependent: :restrict_with_error

  normalizes :email, with: ->(e) { e.to_s.strip.downcase.presence }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :user_id, uniqueness: { scope: :organization_id }, allow_nil: true

  scope :ordered, -> { order(:name) }

  # Team members appear automatically; a person row is created on first use.
  def self.for_user(organization, user)
    organization.people.find_or_create_by!(user:) { |p| p.name = user.name; p.email = user.email }
  end

  def open_checkouts = checkouts.where(status: %w[out partially_returned])
end
