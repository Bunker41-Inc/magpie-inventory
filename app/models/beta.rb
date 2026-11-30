require "csv"

# The free beta (ADR-037). BETA=1 shows a "Beta" label beside the logo and
# "Free during the beta" where people sign up, publishes /beta (what the beta
# means), stamps each new organization with the date it joined, and keeps
# online billing off even if Stripe keys are set.
module Beta
  module_function

  def enabled? = ENV["BETA"] == "1"

  # How much warning owners get before anything costs money. The Terms and
  # the /beta page quote it, so change it here, not in the copy.
  def notice_days = Integer(ENV.fetch("BETA_NOTICE_DAYS", 30))

  # Organizations that joined during the beta, with their owners, for when
  # pricing is decided (bin/rails beta:organizations).
  def organizations_csv
    CSV.generate do |csv|
      csv << [ "Organization", "Address", "Joined the beta", "Owners", "Owner emails" ]
      Organization.where.not(beta_joined_at: nil).order(:beta_joined_at).find_each do |organization|
        owners = organization.owners.to_a
        csv << [ organization.name, organization.slug, organization.beta_joined_at.to_date.iso8601, owners.map(&:name).join("; "), owners.map(&:email).join("; ") ]
      end
    end
  end
end
