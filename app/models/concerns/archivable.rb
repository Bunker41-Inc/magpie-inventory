module Archivable
  extend ActiveSupport::Concern

  included do
    scope :active, -> { where(archived_at: nil) }
    scope :archived, -> { where.not(archived_at: nil) }

    after_commit :record_sync_tombstone, if: -> { saved_change_to_archived_at? && archived? }
    after_destroy_commit { SyncTombstone.record!(self) }
  end

  def record_sync_tombstone = SyncTombstone.record!(self)

  def archived? = archived_at.present?
  def active? = !archived?

  def archive!
    update!(archived_at: Time.current) unless archived?
  end

  def restore!
    update!(archived_at: nil) if archived?
  end
end
