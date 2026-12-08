MAGPIE — APP STORE SCREENSHOTS V2

Audience: people and teams managing stock, tools, and equipment across locations.
Positioning: Everything. Accounted for.

DELIVERABLES
header-people/ — People-led header option (3840 × 1646), preview, and source.
header/ — Apple product-page header PNG (3840 × 1646), preview, and source.
iphone-6.9/ — 10 portrait PNGs, 1320 × 2868 pixels.
ipad-13/ — 10 portrait PNGs, 2064 × 2752 pixels.
preview-iphone.png / preview-ipad.png — overview contact sheets, not upload files.
source/gallery.html — editable campaign typography, copy, colors, and composition.
source/captures/ — original screenshots from the running native iOS application.

UPLOAD ORDER
01 Inventory and assets
02 Individual asset details, condition, and maintenance
03 Team counting
04 Locations
05 Equipment checkouts
06 Replenishment
07 Purchasing and receiving
08 Jobs and materials
09 Reports
10 Daily overview

Use the numbered PNGs in their respective device folders. Keep the first three
screens in sequence so the broad inventory and asset story is immediately clear.

SOURCE AND SCOPE
The application runs locally against its existing demo data. Screens are captured
from the unmodified Hotwire Native iOS app in iOS Simulator. Marketing framing and
copy are separate from the application. No application source code was changed.
No screenshot has been uploaded to App Store Connect.

EDITING
Open source/gallery.html in a browser to view the campaign. The iPhone/iPad
controls select the device. A URL query of ?slide=0 displays a single iPhone
artboard; ?device=ipad&slide=0 displays a single iPad artboard. Indices run 0–9.
Edit the slides array and CSS to revise the campaign. source/export.js contains
the Playwright export function; adjust its destination/base variables if moving
the project. Serve this folder on localhost:4173 when running the exporter.
Preserve the underlying
native captures to keep the product presentation faithful.

APPLE REFERENCES
https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
https://developer.apple.com/help/app-review/guideline-reference/2-3-3-screenshots/

The layout uses accepted large iPhone and 13-inch iPad dimensions. App Store
submission and review are separate from this creative package.
