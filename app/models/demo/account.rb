module Demo
  # The shared demo account on the real site (ADR-046): one login, shown on the sign-in page and given to the app
  # stores' reviewers, for trying Magpie with example data. Everyone who signs in shares it, so what could lock
  # others out, reach real people, put an upload in front of everyone or spend money is turned off (DemoSite,
  # User#demo?), and every night its organization is deleted and built again (DemoResetJob).
  #
  # Only with DEMO_ACCOUNT=1 (magpieinventory.com's deploy settings): other copies (ADR-043) never get a login whose
  # password is published. The separate demo site (DEMO_SITE=1, ADR-035) has its own logins and rebuild instead.
  module Account
    EMAIL = "demo@example.com"
    # Shorter than the 12 characters everyone else needs (Devise's password_length): reviewers type it on a phone.
    PASSWORD = "demo123"
    NAME = "Demo User"
    ORGANIZATION = Demo::Cafe::NAME
    TIME_ZONE = "America/Toronto" # the nightly rebuild is 3am Eastern (config/recurring.yml)

    class Error < StandardError; end

    module_function

    def enabled? = ENV["DEMO_ACCOUNT"] == "1" && !Demo.enabled?

    # Creates the account if it isn't there, puts it back the way it started, and replaces its organization with a
    # fresh copy of the example data at the same address, so open pages and the apps carry on after a reload. All in
    # one transaction: if building fails, yesterday's copy stays. An organization a real person also belongs to is
    # never deleted; the demo login just leaves it.
    def reset!(out: nil)
      ActiveRecord::Base.transaction do
        user = prepare_user
        slug = remove_organizations(user, out:)
        organization = build_organization(user, slug:)
        say(out, "Demo account rebuilt: #{organization.name} (/o/#{organization.slug}/)")
        organization
      end
    end

    def user = User.find_by(email: EMAIL, demo: true)

    def prepare_user
      user = User.find_by(email: EMAIL)
      raise Error, "#{EMAIL} is a regular account here, so it can't become the shared demo account." if user && !user.demo?
      user ||= User.new(email: EMAIL, demo: true)
      # A new password hash would sign everyone out (Devise checks its salt on every request), so only when it's wrong.
      user.password = PASSWORD unless user.persisted? && user.valid_password?(PASSWORD)
      user.assign_attributes(
        name: NAME, time_zone: nil, preferences: {}, staff: false, unconfirmed_email: nil,
        otp_secret: nil, otp_enabled_at: nil, otp_backup_code_digests: [],
        failed_attempts: 0, locked_at: nil, unlock_token: nil, reset_password_token: nil, reset_password_sent_at: nil,
        deletion_requested_at: nil, current_sign_in_ip: nil, last_sign_in_ip: nil
      )
      user.confirmed_at ||= Time.current
      user.accept_current_terms
      user.save!(validate: false) # the password is shorter than everyone else's on purpose
      user.avatar.purge if user.avatar.attached?
      user.user_sessions.where.not(revoked_at: nil).or(user.user_sessions.where(last_seen_at: ...1.day.ago)).delete_all
      user
    end

    def remove_organizations(user, out:)
      slug = nil
      Organization.where(id: user.memberships.select(:organization_id)).order(:id).each do |organization|
        if organization.memberships.joins(:user).where(users: { demo: false }).exists?
          organization.memberships.where(user:).destroy_all
          say(out, "Demo account left #{organization.slug}: other people belong to it, so it isn't deleted.")
        else
          # Same business, same address; a different business (Demo Hardware Co before ADR-086) gets its own.
          slug ||= organization.slug if organization.name == ORGANIZATION
          organization.purge!
        end
      end
      # purge! lifts the ledger's no-deleting rule for the rest of the transaction; put it back before building.
      ActiveRecord::Base.connection.execute("SET LOCAL magpie.purging = 'off'")
      slug
    end

    def say(out, message)
      Rails.logger.info(message)
      out&.puts(message)
    end

    def build_organization(user, slug:)
      organization = Organizations::Setup.call(user:, name: ORGANIZATION, use_case: "cafe", time_zone: TIME_ZONE)
      organization.update!(slug:) if slug && slug != organization.slug
      Demo::Cafe.new(user).populate(organization)
      organization
    end
  end
end
