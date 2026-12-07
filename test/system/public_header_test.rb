require "application_system_test_case"

# The public site's header fits at every width: below 1024px the menu button holds the links, and from 1024px the
# full menu shows, without pushing the page wider than the screen. What's new is in the footer (ADR-062).
class PublicHeaderTest < ApplicationSystemTestCase
  teardown { reset_viewport }

  WIDTHS = [ 390, 768, 1023, 1024, 1279, 1280, 1400 ].freeze

  test "the header fits at every width, and What's new is in the footer" do
    WIDTHS.each do |width|
      viewport(width, 900)
      visit root_path
      overflow = page.evaluate_script(<<~JS)
        (() => {
          const header = document.querySelector("header");
          const row = header.querySelector("nav[aria-label=Main]").parentElement;
          return { page: document.documentElement.scrollWidth - window.innerWidth, row: row.scrollWidth - row.clientWidth };
        })()
      JS
      assert_equal 0, [ overflow["page"], overflow["row"] ].max.clamp(0, nil), "the header is too wide at #{width}px: #{overflow}"

      if width >= 1024
        assert_selector "header nav[aria-label=Main] a", text: "Features", visible: true
      else
        assert_no_selector "header nav[aria-label=Main]", visible: true
        find("header summary[aria-label=Menu]").click
        assert_selector "header details a", text: "Features", visible: true
      end
      assert_selector "footer a", text: "What's new", visible: :all
    end
  end
end
