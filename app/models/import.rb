class Import < ApplicationRecord
  include TenantScoped

  MAX_ROWS = 50_000
  MAX_FILE_SIZE = 20.megabytes

  belongs_to :user
  has_many :rows, -> { order(:row_number) }, class_name: "ImportRow", dependent: :delete_all
  has_one_attached :file

  scope :recent, -> { order(created_at: :desc) }

  def option(key) = options[key.to_s]
  def finished? = status.in?(%w[completed failed])
  def progress_percent = valid_count.zero? ? 0 : (processed_count * 100.0 / valid_count).round
end
