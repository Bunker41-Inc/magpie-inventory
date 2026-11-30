# What a till system sold, from its export (ADR-034): parsed and matched by
# Sales::Parse, previewed, then taken off stock by Sales::Apply.
class SalesImport < ApplicationRecord
  include TenantScoped

  belongs_to :user, optional: true
  belongs_to :location, optional: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  validates :status, inclusion: { in: %w[previewed applied] }
  validates_same_organization :location

  # Results that mean a line is done: taken off, waiting for approval, or taken
  # off by an earlier upload of the same file.
  DONE = %w[applied pending earlier].freeze

  def applied? = status == "applied"
  def line_key(line) = "#{line['item_id']}:#{line['location_id']}"
  def result_for(line) = results[line_key(line)]
  def failed_lines = lines.reject { |l| result_for(l).in?(DONE) }

  # The earlier import that already took this line off stock, when the same
  # file (by checksum) was uploaded and applied before. Uploading a file again
  # after fixing unmatched rows then only takes off what wasn't taken off yet.
  def taken_by(line) = already_taken[line_key(line)]

  def already_taken
    @already_taken ||= if checksum.blank? then {}
    else
      organization.sales_imports.where(checksum:, status: "applied").where.not(id:).order(:applied_at, :id).each_with_object({}) do |earlier, taken|
        earlier.results.each { |key, result| taken[key] ||= earlier if result.in?(%w[applied pending]) }
      end
    end
  end
end
