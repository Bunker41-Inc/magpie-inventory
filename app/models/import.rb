class Import < ApplicationRecord
  include TenantScoped

  MAX_ROWS = 50_000
  MAX_FILE_SIZE = 20.megabytes
  # What a file brings in: items with their stock, or what sold or was used, taken off stock (ADR-068).
  KINDS = %w[items sales].freeze

  belongs_to :user
  has_many :rows, -> { order(:row_number) }, class_name: "ImportRow", dependent: :delete_all
  has_one_attached :file

  scope :recent, -> { order(created_at: :desc) }
  scope :sales, -> { where(kind: "sales") }

  validates :kind, inclusion: { in: KINDS }

  def sales? = kind == "sales"
  def option(key) = options[key.to_s]
  def finished? = status.in?(%w[completed failed])
  def progress_percent = valid_count.zero? ? 0 : (processed_count * 100.0 / valid_count).round

  # How long a queued import can sit before its page says it's waiting, and what to check. The job sets started_at
  # (Imports::Run, Sales::Apply); until then updated_at is when Import was pressed.
  WAITING_NOTICE_AFTER = 2.minutes

  def waiting_to_start? = status == "importing" && started_at.nil? && updated_at < WAITING_NOTICE_AFTER.ago
end
