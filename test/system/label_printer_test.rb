require "application_system_test_case"

# Bluetooth label printing (ADR-063): the page draws each label at the printer's 8 dots per mm and builds the
# Phomemo M110's commands; the app only delivers them. Here the drawing and the commands, in a real browser.
class LabelPrinterSystemTest < ApplicationSystemTestCase
  setup do
    @org, @user, = setup_org
    @item = create_item(@org, name: "Ladder, 8 ft fibreglass")
    sign_in_as @user
  end

  test "a 40 x 30 mm label becomes 320 x 240 dots and one M110 job, sent in small pieces" do
    visit in_org(@org, "/labels/new?item_ids[]=#{@item.id}")
    assert_no_selector "button", text: "Print on Bluetooth printer", visible: true # a browser keeps the PDF

    result = page.evaluate_async_script(<<~JS, in_org(@org, "/labels"))
      const done = arguments[arguments.length - 1]
      Promise.all([ import("lib/label_raster"), import("lib/printers/phomemo"), import("lib/http") ]).then(async ([ raster, phomemo, http ]) => {
        const form = new FormData(document.querySelector("form[action$='/labels']"))
        form.set("template", "thermal_40x30")
        const response = await fetch(arguments[0], { method: "POST", body: form, headers: { Accept: "application/json", "X-CSRF-Token": http.csrfToken() } })
        const drawing = await response.json()
        const r = raster.rasterize(drawing.labels[0], { widthMm: drawing.width_mm, heightMm: drawing.height_mm, dotsPerMm: 8, maxWidthDots: 384 })
        const job = phomemo.m110Job(r)
        const hex = (bytes) => Array.from(bytes, b => b.toString(16).padStart(2, "0")).join(" ")
        done({ width: r.width, height: r.height, black: r.bits.reduce((n, b) => n + (b ? 1 : 0), 0),
               first: job.slice(0, 4).map(w => hex(w.data)), last: hex(job.at(-1).data), pieces: job.length - 5,
               biggest: Math.max(...job.map(w => w.data.length)), delays: [ job[0].delay, job[4].delay, job.at(-2).delay, job.at(-1).delay ],
               base64: phomemo.toBase64(Uint8Array.from([ 0x1b, 0x4e ])) })
      }, error => done({ error: String(error) }))
    JS

    assert_nil result["error"]
    assert_equal [ 320, 240 ], [ result["width"], result["height"] ], "8 dots per mm"
    assert_operator result["black"], :>, 500, "the QR code and text are drawn"
    assert_equal [ "1b 4e 0d 05", "1b 4e 04 0a", "1f 11 0a", "1d 76 30 00 28 00 f0 00" ], result["first"], "speed, darkness, labels with gaps, then 40 bytes × 240 rows"
    assert_equal "1f f0 05 00 1f f0 03 00", result["last"], "feed to the next label"
    assert_equal 75, result["pieces"], "9,600 bytes of dots in 128-byte pieces"
    assert_equal 128, result["biggest"]
    assert_equal [ 30, 20, 300, 500 ], result["delays"]
    assert_equal "G04=", result["base64"]
  end

  test "a wide label is kept to the 48 mm print head" do
    visit in_org(@org, "/labels/new?item_ids[]=#{@item.id}")
    width = page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      import("lib/label_raster").then(({ rasterize }) => {
        const label = { title: "Wide", details: ["W1"], bars: [[10, 2], [13, 1]], modules: 40 }
        done(rasterize(label, { widthMm: 50, heightMm: 30, dotsPerMm: 8, maxWidthDots: 384 }).width)
      })
    JS
    assert_equal 384, width
  end

  test "on a phone, Select ticks items for labels" do
    other = create_item(@org, name: "Gloves, nitrile")
    create_item(@org, name: "Tape, duct")
    viewport(390, 844)
    visit in_org(@org, "/items")
    assert_no_selector "input[name='item_ids[]']", visible: true
    click_on "Select"
    find("input[aria-label='Select #{@item.name}']").check
    find("input[aria-label='Select #{other.name}']").check
    assert_text "2 selected"
    click_on "Labels"
    assert_selector "h1", text: "Print labels"
    assert_selector "li", text: @item.name
    assert_selector "li", text: other.name
    assert_no_selector "li", text: "Tape, duct"
  ensure
    reset_viewport
  end
end
