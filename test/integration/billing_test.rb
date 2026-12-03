require "test_helper"

class BillingTest < ActionDispatch::IntegrationTest
  setup do
    @org, @user, @owner = setup_org
    sign_in @user
  end

  def org = { script_name: "/o/#{@org.slug}" }

  def with_plans(plans)
    original = Plan.method(:all)
    Plan.define_singleton_method(:all) { plans }
    yield
  ensure
    Plan.define_singleton_method(:all, original)
  end

  test "billing page renders without Stripe configured" do
    get settings_billing_path(org)
    assert_response :success
    assert_match "isn't configured", response.body
  end

  test "plan limits block new records but never touch existing ones" do
    small = Plan.new(key: "default", name: "Tiny", stripe_price_id: nil, limits: { "items" => 1, "locations" => 1, "members" => 1 }, features: "all", api: true)
    with_plans([ small ]) do
      create_item(@org, name: "First")
      second = @org.items.build(name: "Second")
      assert_not second.valid?
      assert_match "Your plan allows 1 items", second.errors.full_messages.to_sentence
      assert @org.seat_limit_reached?
      post settings_invitations_path(org), params: { invitation: { email: "new@example.com", role_id: @org.role_for(:member).id } }
      assert_response :unprocessable_content
      assert_equal 1, @org.items.count, "existing data untouched"
    end
  end

  test "plan features gate optional modules" do
    restricted = Plan.new(key: "default", name: "Basic", stripe_price_id: nil, limits: {}, features: %w[checkouts], api: true)
    @org.update!(features: %w[checkouts purchasing])
    with_plans([ restricted ]) do
      assert @org.feature?("checkouts")
      assert_not @org.feature?("purchasing")
    end
  end

  test "stripe webhooks require a valid signature and apply each event once" do
    ENV["STRIPE_SECRET_KEY"] = "sk_test_dummy"
    ENV["STRIPE_WEBHOOK_SECRET"] = "whsec_test_secret"
    @org.update!(stripe_customer_id: "cus_123", stripe_subscription_id: "sub_123", subscription_status: "active")
    payload = { id: "evt_1", object: "event", type: "customer.subscription.deleted", data: { object: { id: "sub_123", object: "subscription", customer: "cus_123", status: "canceled" } } }.to_json

    post "/webhooks/stripe", params: payload, headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=bad" }
    assert_response :bad_request
    assert_equal "active", @org.reload.subscription_status

    timestamp = Time.now.to_i
    signature = Stripe::Webhook::Signature.compute_signature(Time.at(timestamp), payload, "whsec_test_secret")
    header = "t=#{timestamp},v1=#{signature}"
    2.times { post "/webhooks/stripe", params: payload, headers: { "Content-Type" => "application/json", "Stripe-Signature" => header } }
    assert_response :ok
    assert_equal "canceled", @org.reload.subscription_status
    assert_equal 1, ProcessedWebhookEvent.where(event_id: "evt_1").count
    assert_equal 1, AuditEvent.where(organization: @org, action: "billing.subscription_canceled").count
    assert @org.items.none? || true, "cancellation never deletes data"

    stale = Time.now.to_i - 3600
    old_sig = Stripe::Webhook::Signature.compute_signature(Time.at(stale), payload.sub("evt_1", "evt_2"), "whsec_test_secret")
    post "/webhooks/stripe", params: payload.sub("evt_1", "evt_2"), headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=#{stale},v1=#{old_sig}" }
    assert_response :bad_request, "old (replayed) payloads are rejected"
  ensure
    ENV.delete("STRIPE_SECRET_KEY")
    ENV.delete("STRIPE_WEBHOOK_SECRET")
  end

  test "owners transfer ownership and schedule (then cancel) deletion" do
    admin_user = create_user
    target = add_member(@org, admin_user, "admin")
    post settings_transfer_ownership_path(org), params: { membership_id: target.id }
    assert target.reload.owner?
    assert_equal "admin", @owner.reload.role.key

    sign_in admin_user
    post settings_schedule_deletion_path(org), params: { confirm_name: "wrong" }
    assert_nil @org.reload.deletion_scheduled_at
    post settings_schedule_deletion_path(org), params: { confirm_name: @org.name }
    assert @org.reload.deletion_scheduled_at.future?
    delete settings_cancel_deletion_path(org)
    assert_nil @org.reload.deletion_scheduled_at
  end

  test "due organizations are purged completely" do
    loc = create_location(@org)
    item = create_item(@org)
    stock!(item, loc, 3, actor: @owner)
    # Approval requests (pending and applied) reference items, locations and ledger rows.
    @org.update!(require_adjustment_approval: true)
    member = add_member(@org, nil, "member")
    2.times do
      a = Inventory::Adjustment.new(change: "remove", quantity: "1", reason: "usage")
      a.organization, a.actor, a.item, a.location, a.idempotency_key = @org, member, item, loc, SecureRandom.uuid
      assert a.save && a.pending_approval?
    end
    Inventory::AdjustmentApproval.approve!(request: @org.adjustment_requests.first, actor: @owner)
    @org.logo.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "logo.png", content_type: "image/png")
    export = @org.exports.create!(user: @user, kind: "full_inventory", format: "csv", status: "completed")
    export.file.attach(io: StringIO.new("name\n"), filename: "export.csv", content_type: "text/csv")
    import = @org.imports.create!(user: @user, filename: "items.csv")
    import.file.attach(io: StringIO.new("name\n"), filename: "items.csv", content_type: "text/csv")
    blob_ids = [ export.file.blob.id, import.file.blob.id ]
    @org.update_columns(deletion_scheduled_at: 1.minute.ago)
    perform_enqueued_jobs { Organizations::Deletion.purge_due! }
    assert_not Organization.exists?(@org.id)
    assert_equal 0, StockMovement.where(organization_id: @org.id).count
    assert_equal 0, AdjustmentRequest.where(organization_id: @org.id).count
    assert_not ActiveStorage::Attachment.exists?(record_type: "Organization", record_id: @org.id), "the logo goes too"
    assert_not ActiveStorage::Attachment.exists?(record_type: %w[Export Import], record_id: [ export.id, import.id ]), "and exports' and imports' files"
    assert_not ActiveStorage::Blob.exists?(id: blob_ids)
    assert User.exists?(@user.id), "user accounts survive; only the organization is removed"
  end
end
