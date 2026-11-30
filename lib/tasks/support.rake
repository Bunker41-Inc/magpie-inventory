# Magpie staff who can use support access (ADR-029). Only from the console:
# there's no screen that makes someone staff.
namespace :support do
  desc "Make a user Magpie support staff: bin/rails 'support:staff[person@example.com]'"
  task :staff, [ :email ] => :environment do |_, args|
    user = User.find_by!(email: args.fetch(:email).to_s.strip.downcase)
    user.update!(staff: true)
    puts "#{user.email} is now support staff.#{' They need two-factor sign-in before opening an organization.' if Support.two_factor_required? && !user.otp_enabled?}"
  end

  desc "Remove a user from Magpie support staff (ends their open sessions)"
  task :unstaff, [ :email ] => :environment do |_, args|
    user = User.find_by!(email: args.fetch(:email).to_s.strip.downcase)
    User.transaction do
      user.update!(staff: false)
      SupportSession.open.where(user:).find_each(&:end!)
    end
    puts "#{user.email} is no longer support staff."
  end
end
