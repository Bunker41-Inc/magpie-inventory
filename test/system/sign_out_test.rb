require "application_system_test_case"

# Signing out clears what this device keeps for working offline (sign_out_controller.js, lib/pwa.js, lib/idb.js).
# Another tab holding those databases open used to leave their deletion waiting, and everything that opened them
# afterwards waited behind it, so the next Sign out did nothing (1.9.1).
class SignOutTest < ApplicationSystemTestCase
  setup do
    @org, @user, _owner = setup_org
  end

  test "signing out from the account page" do
    sign_in_as @user
    visit "/account"
    first("form[data-controller='sign-out'] button").click
    assert_current_path "/users/sign_in"
  end

  test "signing out works while another tab holds the device's data open, and again after signing back in" do
    sign_in_as @user
    visit in_org(@org, "/items")
    hold("stock:#{@user.id}:#{@org.slug}", like: :magpie)
    other = open_new_window
    within_window(other) do
      2.times do
        sign_in_as @user
        visit "/account"
        first("form[data-controller='sign-out'] button").click
        assert_current_path "/users/sign_in", wait: 6
      end
    end
  ensure
    other&.close
  end

  test "a tab that never lets go (an older copy of Magpie still open): signing out asks, then goes ahead" do
    sign_in_as @user
    visit in_org(@org, "/items")
    hold("stock:#{@user.id}:#{@org.slug}", like: :old_tab)
    other = open_new_window
    within_window(other) do
      sign_in_as @user
      visit "/account"
      first("form[data-controller='sign-out'] button").click
      assert_current_path "/users/sign_in", wait: 6
      # Its deletion is still waiting on the old tab, so the device can't be checked: asked, not stuck.
      sign_in_as @user
      visit "/account"
      message = accept_confirm(wait: 6) { first("form[data-controller='sign-out'] button").click }
      assert_match "couldn't check this device", message
      assert_current_path "/users/sign_in", wait: 6
    end
  ensure
    other&.close
  end

  test "a sheet says Signing out from the tap until the page leaves, and goes away when you stay" do
    # A plain button (the header's, on pages outside an organization). Sending the form is held back here, so the
    # sheet stays to be read; it's sent once the device is checked and cleared.
    sign_in_as @user
    visit "/organizations/new"
    page.execute_script("HTMLFormElement.prototype.requestSubmit = function () { window.signOutSent = true }")
    first("form[data-controller='sign-out'] button").click
    within("dialog[data-signing-out][open][aria-labelledby='signing-out-title']") do
      assert_selector "h2", text: "Signing out…"
      assert_text "Clearing what this device keeps for working offline"
    end
    assert_selector "form[data-controller='sign-out'] button[aria-busy='true']", text: "Signing out…"
    page.document.synchronize(6) { raise Capybara::ExpectationNotMet, "not sent" unless page.evaluate_script("window.signOutSent") }

    # The account page's row, with its icon. With the device's data held by an old tab it can't be checked, so it
    # asks; saying no stays, and the sheet goes away.
    visit in_org(@org, "/items")
    hold("stock:#{@user.id}:#{@org.slug}", like: :old_tab)
    other = open_new_window
    within_window(other) do
      sign_in_as @user
      visit "/account"
      first("form[data-controller='sign-out'] button").click
      assert_current_path "/users/sign_in", wait: 6
      sign_in_as @user
      visit "/account"
      dismiss_confirm(wait: 6) { first("form[data-controller='sign-out'] button").click }
      assert_no_selector "dialog[data-signing-out]"
      assert_selector "form[data-controller='sign-out'] button:not([aria-busy])", text: "Sign out"
      assert_no_selector "form[data-controller='sign-out'] button", text: "Signing out…"
      assert_current_path "/account"
    end
  ensure
    other&.close
  end

  private

  # Opens this device's outbox for stock changes in the current tab and keeps it open: as Magpie does now (lib/idb,
  # which lets go when asked), or as a tab running the old code did (never letting go).
  def hold(scope, like:)
    page.evaluate_async_script(<<~JS, "magpie-outbox:#{scope}", scope, like.to_s)
      const [name, scope, like, done] = arguments
      if (like === "magpie") {
        import("lib/outbox").then(async ({ Outbox }) => { window.held = new Outbox(scope); await window.held.pending(); done() })
      } else {
        const request = indexedDB.open(name, 1)
        request.onupgradeneeded = () => request.result.createObjectStore("operations", { keyPath: "id" }).createIndex("createdAt", "createdAt")
        request.onsuccess = () => { window.held = request.result; done() }
      }
    JS
  end
end
