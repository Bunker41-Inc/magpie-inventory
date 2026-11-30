# Builds test data through the real models (so callbacks, sequences and
# invariants hold) rather than raw fixtures.
module TestData
  def create_user(name: "Test User", email: nil, password: "correct horse battery", confirmed: true)
    email ||= "user-#{SecureRandom.hex(4)}@example.com"
    user = User.new(name:, email:, password:, password_confirmation: password)
    user.skip_confirmation! if confirmed
    user.save!
    user
  end

  def create_organization(name: "Acme #{SecureRandom.hex(3)}", owner: nil, **attrs)
    org = Organization.create!(name:, **attrs)
    add_member(org, owner, "owner") if owner
    org
  end

  def add_member(org, user = nil, role_key = "member", locations: [])
    user ||= create_user
    role = org.roles.find_by!(key: role_key.to_s)
    membership = org.memberships.create!(user:, role:)
    locations.each { |loc| membership.membership_locations.create!(organization: org, location: loc) }
    membership
  end

  # A ready-made organization with an owner membership.
  def setup_org(role: "owner", **attrs)
    user = create_user
    org = create_organization(**attrs)
    membership = add_member(org, user, role)
    [ org, user, membership ]
  end

  def create_location(org, name: "Loc #{SecureRandom.hex(3)}", **attrs)
    org.locations.create!(name:, **attrs)
  end

  def create_item(org, name: "Item #{SecureRandom.hex(3)}", **attrs)
    org.items.create!(name:, **attrs)
  end

  def ledger_line(item, location, quantity, reason = "receipt", **attrs)
    Inventory::Ledger::Line.new(item:, location:, quantity:, reason:, **attrs)
  end

  def post_stock(org, actor, lines, kind: "adjustment", key: SecureRandom.uuid, **opts)
    Inventory::Ledger.post!(organization: org, actor:, kind:, idempotency_key: key, lines:, **opts)
  end

  # Seeds starting stock using an owner membership.
  def stock!(item, location, quantity, actor: nil)
    actor ||= item.organization.memberships.joins(:role).find_by(roles: { key: "owner" }) ||
              add_member(item.organization, nil, "owner")
    post_stock(item.organization, actor, ledger_line(item, location, quantity, "initial"))
  end

  def level(item, location, lot: nil)
    StockLevel.find_by(item:, location:, lot:)&.quantity || 0
  end
end
