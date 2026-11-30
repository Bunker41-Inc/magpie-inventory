require "application_system_test_case"

class ApprovalsTest < ApplicationSystemTestCase
  setup do
    @org, @user, @owner = setup_org
    @org.update!(require_adjustment_approval: true)
    @shelf = create_location(@org, name: "Shelf")
    @item = create_item(@org, name: "Gloves")
    stock!(@item, @shelf, 10, actor: @owner)
    member = add_member(@org, nil, "member")
    @requests = [ "2", "3" ].map do |quantity|
      adjustment = Inventory::Adjustment.new(change: "remove", quantity:, reason: "usage")
      adjustment.organization, adjustment.actor, adjustment.item, adjustment.location = @org, member, @item, @shelf
      adjustment.idempotency_key = SecureRandom.uuid
      assert adjustment.save, adjustment.errors.full_messages.to_sentence
      adjustment.request
    end
    sign_in_as @user
  end

  test "select all and approve the waiting requests together" do
    visit in_org(@org, "/adjustment_requests")
    assert_no_selector "[data-bulk-select-target=bar]", visible: true

    check "Select all"
    assert_text "2 selected"
    first_box = find("input[aria-label='Select #{@requests.first.reference}']")
    first_box.uncheck
    assert_text "1 selected"
    assert_equal true, page.evaluate_script("document.querySelector('[data-bulk-select-target=all]').indeterminate")
    first_box.check
    assert_checked_field "Select all"

    find("input[name=note]").fill_in(with: "End of week")
    accept_confirm { click_on "Approve selected" }

    assert_text "Approved 2 requests — stock updated."
    assert_text "Nothing waiting"
    assert_equal 5, @item.reload.quantity_on_hand
    assert @requests.all? { |r| r.reload.approved? && r.decision_note == "End of week" }
  end
end
