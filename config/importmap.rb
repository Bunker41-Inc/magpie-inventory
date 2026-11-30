# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin_all_from "app/javascript/lib", under: "lib"

# Barcode decoding (ZXing). Vendored single-file ESM builds from jsDelivr with
# dependency imports rewritten to these names. Loaded lazily by the scanner
# controller (preload: false) so ordinary pages don't download ~480 KB.
pin "@zxing/browser", to: "zxing/browser.js", preload: false # @0.2.1
pin "@zxing/library", to: "zxing/library.js", preload: false # @0.23.0
pin "ts-custom-error", to: "zxing/ts-custom-error.js", preload: false # @3.3.1
# Hotwire Native bridge: web half of native components (scanner, haptics, offline queue)
pin "@hotwired/hotwire-native-bridge", to: "@hotwired--hotwire-native-bridge.js" # @1.2.2
