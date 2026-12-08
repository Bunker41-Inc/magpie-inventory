require "test_helper"

# A sent order's internal notes stay open: when the delivery is coming, what the vendor said. Comments used to carry
# that (ADR-065); a draft still changes its notes on Edit.
class OrderNotesTest < ActionDispatch::IntegrationTest
  def org = { script_name: "/o/#{@org.slug}" }

  setup do
    @org, @user, = setup_org
    @org.update!(features: %w[purchasing])
    @vendor = @org.vendors.create!(name: "Acme")
  end

  test "people who manage purchasing change a sent order's notes, and it's in the audit log" do
    po = @org.purchase_orders.create!(vendor: @vendor, status: "ordered", notes: "Call before delivery")
    sign_in @user
    get purchase_order_path(po, **org)
    assert_select "summary", "Edit notes"
    patch notes_purchase_order_path(po, **org), params: { purchase_order: { notes: "  Delivery moved to Thursday  " } }
    assert_redirected_to purchase_order_path(po, **org)
    assert_equal [ "Delivery moved to Thursday", "ordered" ], po.reload.values_at(:notes, :status)
    assert AuditEvent.exists?(organization: @org, action: "purchase_order.notes_changed", auditable: po)

    received = @org.purchase_orders.create!(vendor: @vendor, status: "received")
    get purchase_order_path(received, **org)
    assert_select "summary", "Add a note"
  end

  test "a draft changes its notes on Edit, and people who can't manage purchasing can't change them" do
    draft = @org.purchase_orders.create!(vendor: @vendor)
    sign_in @user
    get purchase_order_path(draft, **org)
    assert_select "summary", text: /Add a note|Edit notes/, count: 0
    patch notes_purchase_order_path(draft, **org), params: { purchase_order: { notes: "Too early" } }
    assert_redirected_to edit_purchase_order_path(draft, **org)
    assert_nil draft.reload.notes

    po = @org.purchase_orders.create!(vendor: @vendor, status: "ordered")
    viewer = add_member(@org, nil, "viewer").user
    sign_in viewer
    get purchase_order_path(po, **org)
    assert_select "summary", text: /Add a note|Edit notes/, count: 0
    patch notes_purchase_order_path(po, **org), params: { purchase_order: { notes: "Not mine to say" } }
    assert_nil po.reload.notes
  end
end
