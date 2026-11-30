# Serves Active Storage files only to the people allowed to see them. Blobs
# are looked up by signed id, then the attachment's record must belong to the
# current organization, be it (its logo), or be a profile photo of yourself or
# of one of its members. Otherwise 404 (no existence leak). Outside an
# organization's path only your own photo is served.
class AttachmentsController < ApplicationController
  include ActiveStorage::Streaming

  VARIANTS = %w[thumb medium icon].freeze
  INLINE_TYPES = %w[image/png image/jpeg image/webp image/gif application/pdf].freeze

  def show
    blob = ActiveStorage::Blob.find_signed(params[:signed_id])
    attachment = blob && ActiveStorage::Attachment.includes(:record).find_by(blob_id: blob.id)
    raise ActiveRecord::RecordNotFound unless attachment && visible?(attachment.record)

    target = blob
    if VARIANTS.include?(params[:variant]) && attachment.variable? && named_variant?(attachment, params[:variant])
      target = attachment.variant(params[:variant].to_sym).processed.image.blob
    end

    response.headers["Cache-Control"] = "private, max-age=300"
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

  # Fetching a file isn't choosing an organization: the switcher loads every
  # organization's logo, which must not change where you land next time.
  def remember_organization(*) = nil
end
