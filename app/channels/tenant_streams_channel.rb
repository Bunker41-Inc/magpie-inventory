# Turbo Streams with authorization. A signed stream name alone proves the
# server rendered it once — not that the subscriber may still see it (a member
# could have been removed since). Each subscription re-checks that the
# streamable record belongs to an organization where the user has an active
# membership, and that they can see its location when it has one.
class TenantStreamsChannel < ApplicationCable::Channel
  extend Turbo::Streams::Broadcasts, Turbo::Streams::StreamName
  include Turbo::Streams::StreamName::ClassMethods

  def subscribed
    stream_name = verified_stream_name_from_params
    if stream_name && authorized?(stream_name)
      stream_from stream_name
    else
      reject
    end
  end

  private

  def authorized?(stream_name)
    record = GlobalID::Locator.locate(stream_name.split(":").first)
    return false unless record.respond_to?(:organization_id)
    membership = current_user.memberships.active.find_by(organization_id: record.organization_id)
    return false unless membership
    record.respond_to?(:location) && record.location ? membership.location_permitted?(record.location) : true
  rescue ActiveRecord::RecordNotFound, URI::Error, ArgumentError
    false
  end
end
