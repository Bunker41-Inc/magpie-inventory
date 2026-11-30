module AttachmentsHelper
  # Tenant-checked URL for an attachment (or one of its named variants).
  # Works in requests and in broadcasts/mailers (falls back to the record's organization).
  def attachment_path(attachment, variant: nil, organization: nil)
    # A logo is served under its own organization, which in the switcher
    # isn't the current one.
    organization ||= attachment.record if attachment.record_type == "Organization"
    organization ||= (current_organization if respond_to?(:current_organization))
    # A profile photo belongs to no organization: outside one, it's your own,
    # served without a prefix.
    organization ||= attachment.record.organization unless attachment.record_type == "User"
    file_path(attachment.blob.signed_id, variant:, script_name: organization ? TenantPath.prefix(organization) : "")
  end
end
