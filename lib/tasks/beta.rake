namespace :beta do
  desc "Print the organizations that joined during the beta, with their owners, as CSV (ADR-037)"
  task organizations: :environment do
    puts Beta.organizations_csv
  end
end
