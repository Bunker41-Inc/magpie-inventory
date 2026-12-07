# Brand

Magpie Inventory: a magpie standing behind a box.

## Files

| File | What it is |
|---|---|
| `source/logo.png`, `source/app-icon.png` | The logo and app icon as supplied (raster). Kept for reference. |
| `app/assets/images/brand/app-icon.svg` | The app icon, traced from `source/app-icon.png`. |
| `app/assets/images/brand/mark.svg` | The bird and box on their own, transparent background. |
| `app/assets/images/brand/mark-monochrome.svg` | One-colour bird and box (Android themed icons). |
| `app/assets/images/brand/logo.svg` | Bird with "Magpie" and "INVENTORY" lettering. |
| `app/assets/images/brand/wordmark.svg` | "Magpie" lettering only. |
| `app/assets/images/brand/logo-email.png`, `logo-print.png` | Generated: the logo for emails (on the page colour) and PDFs (on white). |

The SVGs are the masters. They were traced from the supplied PNGs, with
these clean-ups:

- Edges smoothed. The source images had compression noise.
- The white outline around the box was rebuilt as an even 33-unit gap where
  the box overlaps the bird. White on the source's cream was too faint to
  trace reliably.
- The logo uses the app icon's bird, which is the same drawing in slightly
  different proportions, and drops the soft white glow around the box in the
  supplied logo.

If a designer supplies vector files, replace the masters and keep the
`class="logo-*"` attributes: the app's stylesheet uses them to recolour the
logo in dark mode.

## Colours

Design direction D (ADR-056): white cards on a cool grey page, Magpie teal as
the one accent, never cream, paper or beige.

| Token | Light | Dark | From |
|---|---|---|---|
| `--brand-ink` | `#121115` | | the magpie's body (the logo keeps it) |
| `--brand-teal` | `#055c54` | | the box and tail (the logo keeps it) |
| `--ink` | `#0e1116` | `#f3f6fa` | text |
| `--accent` | `#00675e` | `#3ddbc3` (buttons with dark text, links) | the box's teal, a touch brighter on screens |
| `--canvas` | `#f2f4f7` | `#0a0d12` | cool grey page; blue-black at night ("Night Shift") |
| `--surface` | `#ffffff` | `#141922` | cards, sheets, fields |
| App icon tile | `#ffffff` | | the icon, favicon and light launch screens |

Headings, big numbers and the public site's display type use
`--font-display`: SF Pro Rounded (`ui-rounded`) on Apple devices and the
system font elsewhere. No web fonts are loaded (ADR-038).

Teal is the only accent. It fills primary buttons and progress bars, and
marks in-progress statuses (counting, picking, importing), checkboxes and
radio buttons (`accent-color`). Blue is kept for information: notes,
banners, and things checked out or on order. Amber, red and green are
warnings, problems and success.

Hovered rows and cards turn a pale teal (`--hover`) so they stand apart
from the grey page. Field borders (`--line-field`) are darker than the
lines around cards and tables.

All text colour pairs meet WCAG 2.2 AA (4.5:1) in both themes, including on
hovered rows. The accent, focus ring and field borders are at least 3:1
against every background. On dark
backgrounds the logo's body turns charcoal (`--logo-body: #47454d`) and the
teal lightens so the magpie stays visible.

The magpie also talks in the app: its lines, the rules behind them and a brief for an illustration set are in
[MAGPIE_VOICE.md](MAGPIE_VOICE.md).

## Where it appears

- Sidebar and sign-in header: app icon tile plus the "Magpie" wordmark
  (`shared/_brand_lockup`).
- Landing page: the full logo.
- Browser tab, home screen, installed app: `public/icon.svg`, `icon.png`,
  `icon-192.png`, `icon-maskable.png`, `apple-touch-icon.png` and
  `favicon.ico`.
- PWA launch screen: iOS ignores the manifest, so `public/splash/` holds an
  image for each iPhone and iPad size in both orientations
  (`BrandHelper::SPLASH_SCREENS`): the logo on white, and on the dark canvas
  for dark mode. Apple doesn't document `prefers-color-scheme` for launch
  images (other sites rely on it), so the dark links come after the light
  ones: if iOS ignores the query, the white image still shows. iOS caches the
  launch image when the app is added to the home screen, so a later theme
  change may not show until it's re-added. On Android the browser builds the
  launch screen from the manifest's `background_color` and icon. Shipped
  browsers have no dark-mode variant of that, so it stays white.
- Native apps: the iOS `AppIcon`, `LaunchLogo` (with a dark-mode image),
  `LaunchBackground` (white, dark canvas in dark mode) and `AccentColor`;
  the Android adaptive icon (`ic_launcher_foreground`,
  `ic_launcher_monochrome`, white background) and the Android 12 launch
  screen (`ic_splash` and `splash_background`, with night variants).
- Emails: the logo above a white card (`layouts/mailer.html.erb`), loaded
  from the app's host (`config.action_mailer.asset_host`). It's an opaque
  PNG on the page colour so mail apps that darken backgrounds can't hide the
  black lettering. Devise's emails use the same layout.
- PDFs: the logo top right on count sheets, pick lists and report exports
  (`PdfDocument.header`). Purchase orders are left without it: they go to
  the organization's suppliers under the organization's name.

## Store artwork

`design/store/`, ready to upload:

| Folder or file | For | Size |
|---|---|---|
| `app-store/iphone-6.9/` | App Store, 6.9-inch iPhone (smaller iPhones are scaled from it) | 1290 x 2796 |
| `app-store/ipad-13/` | App Store, 13-inch iPad (the app runs on iPad) | 2048 x 2732 |
| `app-store/icon-1024.png` | Same art as the icon Xcode bundles, if a listing tool asks for it | 1024 x 1024 |
| `google-play/phone/` | Google Play phone screenshots | 1080 x 1920 |
| `google-play/feature-graphic.png` | Google Play feature graphic | 1024 x 500 |
| `google-play/icon-512.png` | Google Play hi-res icon (32-bit PNG) | 512 x 512 |

Six screenshots per set, each a caption over a real capture of the app.
`test/store/capture.rb` opens the sample workspace in headless Chrome at
each device's size and asks for pages the way the native apps do, so each
capture is what the app's web view shows. The data is the sample workspace,
with its "sample" notice turned off, and a teammate's counts added so the
review screen has differences. The apps draw their own navigation and tab
bars around that view, which the captures leave out. Captions and their
claims are in `BrandAssets::Store::SLIDES`. Screenshot images have no alpha channel,
which the App Store requires.

Not made: Google Play tablet screenshots, App Store preview videos, and
listing text.

## Regenerating

After changing a master:

```sh
bin/rails brand:assets   # needs rsvg-convert and ImageMagick: brew install librsvg imagemagick
```

This re-renders every icon, favicon, launch image, email/print logo and
native icon (`lib/brand_assets.rb`). Commit the results. To support a new
iPhone or iPad size, add it to `BrandHelper::SPLASH_SCREENS` and run the task
again.

After the app's screens change:

```sh
bin/rails brand:store    # captures with headless Chrome, then frames (lib/brand_assets/store.rb)
SKIP_CAPTURE=1 bin/rails brand:store   # re-frame the last captures, e.g. after editing captions
```

Captions use Avenir Next, which comes with macOS; elsewhere the text falls
back to another sans-serif font.
