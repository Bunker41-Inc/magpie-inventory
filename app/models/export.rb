# A file produced in the background (large reports, full data export). The
# file is private: downloads go through ExportsController with permission
# checks, and expire after 7 days.
class Export < ApplicationRecord
  include TenantScoped

  belongs_to :user
  has_one_attached :file

  scope :recent, -> { order(created_at: :desc) }

  def completed? = status == "completed"
  def failed? = status == "failed"
  def pending? = status.in?(%w[queued processing])
  def expired? = expires_at.present? && expires_at.past?

  def title
    case kind
    when "full_archive" then "Everything"
    when "full_inventory" then "All inventory data"
    else Reports.find(kind)&.title_for(filters["view"]) || kind.humanize
    end
  end
end
