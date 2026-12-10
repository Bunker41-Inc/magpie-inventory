# Serves Active Storage files only to the people allowed to see them. Blobs
# are looked up by signed id, then the attachment's record must belong to the
# current organization, be it (its logo), or be a profile photo of yourself or
# of one of its members. Otherwise 404 (no existence leak). Outside an
# organization's path only your own photo is served.
class AttachmentsController < ApplicationController
  include ActiveStorage::Streaming

  VARIANTS = %w[thumb medium icon].freeze
  INLINE_TYPES = %w[image/png image/jpeg image/webp image/gif application/pdf].freeze
  # What's at an address never changes: a new photo, logo or file is a new blob with a new signed id, and a variant's
  # name is part of the address. So the browser keeps it a year, on this device only ("private": never a shared
  # cache), and a list's photos come from the device after the first visit (ADR-087). Someone who loses access keeps
  # only what their browser already loaded; anything else is checked as before.
  CACHE_CONTROL = "private, max-age=31536000, immutable".freeze

  def show
    blob = ActiveStorage::Blob.find_signed(params[:signed_id])
    attachment = blob && ActiveStorage::Attachment.includes(:record).find_by(blob_id: blob.id)
    raise ActiveRecord::RecordNotFound unless attachment && visible?(attachment.record)
    attachment.blob = blob # the one just found, or Active Storage loads it again

    target = blob
    if VARIANTS.include?(params[:variant]) && attachment.variable? && named_variant?(attachment, params[:variant])
      target = variant_blob(attachment, params[:variant].to_sym)
    end

    response.headers["Cache-Control"] = CACHE_CONTROL
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Content-Security-Policy"] = "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; sandbox"
    disposition = INLINE_TYPES.include?(target.content_type) ? :inline : :attachment
    send_blob_stream(target, disposition:)
  end

  private

  def visible?(record)
    case record
    when User then record == current_user || current_organization&.memberships&.exists?(user_id: record.id)
    when Organization then record == current_organization
    else current_organization.present? && record.try(:organization_id) == current_organization.id
    end
  end

  # Only variants declared for this attachment (a photo's thumb, a logo's or
  # profile photo's icon); any other name serves the original rather than raising.
  def named_variant?(attachment, name)
    attachment.record.attachment_reflections[attachment.name]&.named_variants&.key?(name.to_sym)
  end

  # A variant already made (at upload for an item's photos, or on an earlier view): its file in one query, where
  # Active Storage takes three (the variant's record, its attachment, then its blob). One not made yet is made now.
  def variant_blob(attachment, name)
    variant = attachment.variant(name)
    made = attachment.blob.variant_records.eager_load(image_attachment: :blob).find_by(variation_digest: variant.variation.digest)
    made&.image_attachment&.blob || variant.processed.image.blob
  end

  # Fetching a file isn't choosing an organization: the switcher loads every
  # organization's logo, which must not change where you land next time.
  def remember_organization(*) = nil
end
