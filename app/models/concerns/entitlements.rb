# Plan limits. Checked when creating records; never used to delete or hide
# existing data (a downgraded or lapsed organization keeps everything).
module Entitlements
  extend ActiveSupport::Concern

  USAGE = {
    "members" => ->(org) { org.memberships.active.count + org.invitations.pending.count },
    "items" => ->(org) { org.items.active.count },
    "locations" => ->(org) { org.locations.active.count },
    "custom_fields" => ->(org) { org.custom_field_definitions.active.count }
  }.freeze

  def plan = Plan.find(plan_key)
  def entitlement(resource) = plan.limit(resource)
  def usage(resource) = USAGE.fetch(resource.to_s).call(self)

  def within_limit?(resource, adding: 1)
    limit = entitlement(resource)
    limit.nil? || usage(resource) + adding <= limit
  end

  def seat_limit_reached? = !within_limit?(:members)

  def subscription_active?
    %w[active trialing].include?(subscription_status) || subscription_status == "none" && plan.stripe_price_id.nil?
  end

  def subscription_lapsed? = %w[past_due unpaid canceled incomplete_expired].include?(subscription_status)
end
