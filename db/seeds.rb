# Development seed data, and the demo site's (DEMO_SITE=1, ADR-035). Skipped
# on the real site: `db:prepare` runs seeds when it creates a fresh database
# (first deploy), so this must not fail the boot.
if Rails.env.production? && !Demo.enabled?
  puts "Skipping development seeds in production."
  return
end

user = User.find_or_initialize_by(email: "demo@example.com")
if user.new_record?
  user.assign_attributes(name: "Demo Owner", password: Demo::PASSWORD, password_confirmation: Demo::PASSWORD)
  user.skip_confirmation!
  user.save!
end

unless user.organizations.exists?(name: "Demo Hardware Co")
  org = Organizations::Setup.call(user:, name: "Demo Hardware Co", use_case: "tools_equipment", main_place: Organizations::SampleData::MAIN_PLACE)
  Organizations::SampleData.new(user).populate(org)
  puts "Created #{org.name} (/o/#{org.slug}/)"
end

# A Magpie support staff member, to try support access (ADR-029): grant it as
# the demo owner in Settings › Support access, then open it at /support. Never
# on the demo site, where its password would be public.
unless Demo.enabled?
  staff = User.find_or_initialize_by(email: "support@example.com")
  if staff.new_record?
    staff.assign_attributes(name: "Sam Support", password: "support password 123", password_confirmation: "support password 123", staff: true)
    staff.skip_confirmation!
    staff.save!
  end
end

# Example businesses with an owner and a frontline login each, all with the
# demo password: cafe., plumbing., salon. and clothing.owner@example.com, and
# cafe.crew, plumbing.tech, salon.stylist and clothing.staff@example.com.
load Rails.root.join("db/seeds/industry_examples.rb")
IndustryExamples.call(password: Demo::PASSWORD)

puts "Sign in as demo@example.com / demo password 123"
puts "Support staff: support@example.com / support password 123 (then /support)" unless Demo.enabled?
puts "Example businesses (same password): cafe.owner / cafe.crew, plumbing.owner / plumbing.tech, salon.owner / salon.stylist, clothing.owner / clothing.staff @example.com"
puts "For a 30,000-part account on the same login: bin/rails demo:large"
