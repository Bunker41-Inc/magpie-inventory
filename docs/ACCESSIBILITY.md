# Accessibility

Target: **WCAG 2.2 level AA** for the web app (which is also what the iOS and Android apps show for every screen
except the native scanner). Audit run 2026-11-12. This is an engineering audit, not a certification: no
assistive-technology user has tested the app yet (see §5).

## 1. How it is checked

The audit runs on every CI build: `test/system/accessibility_test_case.rb` holds it, and four files use it so CI's
parallel system-test jobs share the work (`accessibility_test.rb`, every screen at desktop width;
`accessibility_phone_dark_test.rb`; `accessibility_crew_test.rb`; `accessibility_pages_and_states_test.rb`):

| Check | What it covers |
|---|---|
| Desktop crawl | Starts at the dashboard and follows every in-app link, running [axe-core](https://github.com/dequelabs/axe-core) 4.14 (WCAG 2.0/2.1/2.2 A + AA rules and axe best practices) once per kind of page. Ids are collapsed and `tab`/`view`/`filter` states kept, so new screens are audited without editing the test. **170 page types.** |
| Phone + dark crawl | The same crawl at **320 px** (the WCAG reflow width, equal to 400% zoom) in the **dark theme**, also failing on any horizontal page scroll (WCAG 1.4.10). **169 page types.** |
| Signed-out pages | Sign in (and failed sign in), sign up (with errors), password reset request and reset form, confirmation, unlock, two-step code, terms, privacy, help, invitations (valid and invalid), 404s. |
| States | A form returned with errors, organization switcher, filters and item menus open, the new-category dialog, the approvals selection bar, the phone "More" sheet. |
| Keyboard | Skip link moves focus to the content; after a page change focus starts at the content and the page title is announced; a form returned with errors focuses its error summary; saved messages are announced; Escape closes dialogs and focus returns to the opener. |

The data set has one of most things (counts in every state, purchase orders, check-outs, lots, serials, approvals,
imports, API tokens, webhooks…) so the crawl reaches nearly every screen. Full findings of the last run:
`tmp/accessibility/crawl.txt`, `tmp/accessibility/phone-dark.txt`.

Colour tokens were also checked pairwise: every text colour on every background it can sit on, in both themes, is
at least 4.5:1, and the accent fill, focus ring and field borders are at least 3:1 (WCAG 1.4.11). Re-checked for design
direction D (ADR-056, December 2026): light canvas `#f2f4f7`, ink `#0e1116` (17:1), muted `#4a5361` (6.9:1 on fill),
field borders `#7a8494` (3.8:1 on white); dark canvas `#0a0d12`, muted `#a3aebf` (6.5:1 on fill), field borders
`#7a869a` (≥3:1 on every dark surface).

**Rule exceptions:** `target-size` is switched off only while a menu is open, because an open menu covers the
controls behind it on purpose. No other rules are disabled.

## 2. What the audit found and what changed

Before the fixes, all 171 page types had at least one violation (most came from shared layout pieces).

| Finding | Where | Fix |
|---|---|---|
| Text below 4.5:1 contrast | "Faint" grey text everywhere (3.0–3.4:1), green badges (4.49:1), dark-mode faint text, white text on hovered primary buttons and on danger buttons in dark mode (2.5:1) | New `--faint`, `--success`, dark `--faint` and `--accent-hover` values; new `--on-danger` token for text on danger buttons |
| Faded rows | Reorder suggestions without a vendor and hidden custom fields were drawn at 60% opacity, taking their text below 4.5:1 | Rows keep full contrast; the disabled checkbox and "Set a vendor" / "Hidden" text say why |
| Accessible name doesn't contain the visible text (breaks voice control: "click Harbor Tools") | Organization switcher, Filters button | Visible text is the name; extra context is screen-reader-only text |
| Buttons with no name on phones | CSV, PDF, Print, People, What to reorder, Labels, Count here, Add photo, Filter, Sort: their text was `display: none` below 640 px | Text is visually hidden but still read (`sr-only sm:not-sr-only`) |
| Links told apart by colour only | Links inside sentences (`.link`), footer Terms/Privacy | Links are underlined |
| Wide content not reachable by keyboard | Report tables, import preview, API code samples and endpoint table at 320 px | Focusable, labelled scroll regions; the API endpoint table no longer widens the page |
| Missing structure | No `h1` on the category page, empty table headers (reorder, lots, serials), toasts outside any landmark | `h1` when the category form is a page (`h2` in the dialog), screen-reader-only header text, toasts in a "Messages" region |

Problems axe cannot see, found by reading the code and fixed:

| Finding | Why it matters | Fix |
|---|---|---|
| Messages after Turbo navigation were not announced | Turbo replaces `<body>`, so the toast's live region arrived already filled; screen readers don't read those. "Saved", "Approved" and error toasts were silent | Permanent `#announcer` live regions (`shared/_announcer`); toasts speak through them, errors assertively |
| Page changes were silent | Turbo has no page load, so screen readers weren't told a new page opened and keyboard focus was left on `<body>` | After each Turbo page change, focus moves to `<main>` (unless the page autofocuses a field) and the title is announced. Live morph refreshes don't move focus. Native apps skip the announcement because they announce screen changes themselves |
| Form errors not announced or linked | Error summaries arrived inside the re-rendered page; invalid fields weren't marked | Focus moves to the error summary after a failed submit; invalid fields get `aria-invalid="true"` and a red border (`config/initializers/field_error_proc.rb`, replacing Rails' meaningless wrapper `div`) |
| Error toasts vanished after 8 seconds | Too short for some readers (WCAG 2.2.1) | Error toasts stay until dismissed; notices last 6 seconds and pause while hovered or focused; no slide animation with reduced motion |

**UX audit (2026-11-25), on a 30,000-part account at real phone width (390 px by device emulation; Chrome won't size a
window below 500 px):**

| Finding | Fix |
|---|---|
| Touch targets under 44 px on touch screens: small buttons, segmented tabs, the settings menu, checkbox and radio rows | `btn-sm`, `btn-icon`, `nav-item` and segmented options are at least 44 px on `pointer: coarse`; checkbox rows `min-h-11` |
| Screen-reader-only text in table headers (`position: absolute`) escaped clipped cards and widened pages sideways (serial numbers: 208 px at 390) | `.table` is `relative` |
| Long text ran under select arrows: `select.input`'s padding sat in the components layer, which loses to `.input`'s utilities | The rule is outside the layers |
| Names, part numbers and paths cut off where rows differ; shelves named without their aisle | `line-clamp-2` row titles; full location paths (`location_label`, `Location.path_names`) |
| Tables unusable at 390 px (PO, What to order, count orders, moves, single activity, serials, lots, reports, stock by site, imports, API docs) | One pattern for every data table (`scroll_table` helper): the identifying column (and a checkbox column before it) stays pinned, every other column is kept and swipes; text columns marked `wide` don't squeeze below 10rem on phones. Where a decision is made (To order, Suggested, Move) that number comes right after the item. Receiving keeps Still expected under the item instead: the Arrived now box has to stay in view |
| A pinned column and the columns that scroll looked the same, so "swipe" had nothing to point at; the hint showed even when nothing scrolled | While a table is wider than its box (`table-scroll` controller), the moving headers turn pale green (`--accent-soft` / `--accent-ink`: 6.7:1 light, 7.7:1 dark) beside the solid pinned one, the pinned column gets an edge and, once scrolled, a shadow. The pinned column is drawn first. The swipe hint shows only when the table overflows |
| Dropdowns of hundreds of locations, vendors or time zones had to be scrolled by eye, worst on a phone | Past 10 options a dropdown is a searchable list (ADR-031): a combobox search box with `aria-activedescendant` over a listbox, arrow keys, Enter, Escape, typing on the closed field starts a search; the button reads "Label: value"; the hidden select is `aria-hidden` with `tabindex=-1` |
| Simulated usability test (ADR-032): a cut-off dropdown list didn't look scrollable; Save and Cancel crowded together at large text; the email banner pushed Save under the tab bar; place checkboxes in two squeezed columns at 125% text; "Find an i"; report tables wrapping names a word per line on a tablet | Scroll shadows on the list's edges; wider, further-apart form buttons on touch screens; a one-line email banner on phones that can be put away for the session, with the dark-mode info blue raised to 8.4:1; one column of checkboxes until there's room; search beside the filters only at `lg`; a width floor for pinned and text columns whenever a table overflows, and empty columns left out on screen |
| Crew screens (ADR-033) for store staff who may be in a hurry, gloved or new | Big targets (tiles at least 112 px tall, 56 px reason buttons, 48 px quantity controls), one decision per screen, plain words, sections named by headings; a crawl as a crew member at 320 px passes axe and reflows (`accessibility_test.rb`) |
| Industry screens (ADR-034): Use stock, kits, Restock my van, the size and colour grid, sales imports (a kind of import since ADR-068; its kind is a radio group with a legend) | Same patterns as the crew screens (big targets, one decision per screen); the grid's inputs are labelled by size, colour and place; the add-with-sizes link is a full-width row (it failed the 24 px target check at 320 px as an inline link); all crawled by `accessibility_test.rb` |

Found along the way: **opening an invitation link while signed in crashed the page**, so existing users couldn't
join another organization. Fixed, with the first tests of invitation acceptance
(`test/integration/invitation_acceptance_test.rb`), and the page now warns up front when you're signed in with a
different email than the one invited.

## 3. Already in place before the audit

`lang` on every page, a skip link, visible `:focus-visible` rings, native `<dialog>` (focus trapped, Escape closes,
focus returns), labelled icon buttons, form labels, `prefers-reduced-motion` support, live regions on the
counting, receiving and scanner screens, typed entry as an alternative to the camera scanner, and status shown as text
as well as colour.

## 4. Native apps

Most screens are the web app, so the results above apply. Native screens reviewed in code:

* The scanner close and torch buttons are labelled; iOS exposes the torch state and announces banners.
* **Gap:** the native scanner screens have no "type a code" fallback (the web scanner has one). Someone who can't
  aim a camera must close the scanner and use the web search instead.
* **Gap:** Android doesn't announce scan results to TalkBack (iOS does, through its banner).
* Web content uses fixed pixel font sizes, so it doesn't follow iOS Dynamic Type or Android font scaling inside the
  apps (page zoom still works in browsers).
* **Gap:** the apps' pages don't pinch-zoom (ADR-094), so with the fixed sizes above, enlarging text in the apps
  takes the system's zoom (iOS Zoom, Android magnification).

## 5. Not covered: needs people

* **Screen-reader testing**: VoiceOver (macOS and iOS), NVDA or JAWS on Windows, TalkBack on Android, on the main
  flows (first run, adding an item, updating stock, counting by scanning, approvals). Automated checks catch only
  part of what real users run into.
* Voice control and switch access on the counting screen.
* Plain-language and cognitive review of help articles and error messages.
* **PDF exports** (labels, count sheets, purchase orders) are untagged Prawn PDFs, so screen readers
  can't read their structure. CSV/XLSX exports are the accessible alternatives for data.
* HTML emails haven't been audited.
* The public accessibility statement is [ACCESSIBILITY.md](../ACCESSIBILITY.md). Update it after the screen-reader test,
  and whenever a known limitation is fixed.

## 6. Working on it

* Run `bin/rails test test/system/accessibility*_test.rb`; read `tmp/accessibility/*.txt` for every finding.
* Use the colour tokens; check new token values for 4.5:1 on `canvas`, `surface`, `surface-raised`, `fill` and
  `hover` in both themes. Form fields use `border-line-field` (3:1), not `border-line`.
* Don't hide button text with `hidden`; use `sr-only sm:not-sr-only`. Don't fade content with opacity.
* Put wide tables in `overflow-x-auto` wrappers with `tabindex="0" role="region" aria-label="…"`.
* Use `announce()` from `lib/accessibility.js` for messages that appear without a page change.
* Turn a rule off only for a specific state, with the reason in the test.
