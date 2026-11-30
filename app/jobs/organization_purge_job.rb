class OrganizationPurgeJob < ApplicationJob
  queue_as :default
  def perform = Organizations::Deletion.purge_due!
end
