# validates :logo, image: true — an uploaded picture must be a PNG, JPEG or
# WebP under 5 MB. No SVG: it can carry scripts.
class ImageValidator < ActiveModel::EachValidator
  TYPES = %w[image/png image/jpeg image/webp].freeze
  MAX_SIZE = 5.megabytes

  def validate_each(record, attribute, value)
    return unless value.attached?
    record.errors.add(attribute, "must be a PNG, JPEG or WebP image") unless TYPES.include?(value.blob.content_type)
    record.errors.add(attribute, "must be smaller than 5 MB") if value.blob.byte_size > MAX_SIZE
  end
end
