class AddBetaJoinedAtToOrganizations < ActiveRecord::Migration[8.1]
  # The beta (ADR-037): which organizations joined while it ran, so whatever
  # is decided for them when pricing arrives can be honoured.
  def change
    add_column :organizations, :beta_joined_at, :datetime
  end
end
