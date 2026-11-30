# Sign-up saved each person's device time zone as their own, back when it only
# seeded new organizations. Now that a person's zone sets the times they see,
# those would put anyone whose device differed from their organization on a
# clock they never chose. Nobody picked them for that, so clear them: people
# see their organization's clock until they choose a zone in Your account.
class ClearSignupTimeZones < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE users SET time_zone = NULL WHERE time_zone IS NOT NULL"
  end

  def down
    # Nothing to put back.
  end
end
