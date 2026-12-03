# Accessibility

Magpie aims to meet **WCAG 2.2 level AA** in the web app, Help and the public site, and in the screens the iOS and
Android apps show from the web. This page says where that stands, what's known not to work, and how to tell us when
something gets in your way. The full audit, and how the checks work: [docs/ACCESSIBILITY.md](docs/ACCESSIBILITY.md).

## How it's checked

* Every CI build crawls the app with [axe-core](https://github.com/dequelabs/axe-core), about 170 kinds of page. It runs
  once on a desktop and again at 320 px wide (equal to 400% zoom) in the dark theme. Any WCAG A or AA violation, or any
  page that scrolls sideways, fails the build.
* Tests also cover the keyboard: the skip link, where focus goes after a page change or a form error, spoken messages,
  and dialogs that close with Escape and return focus.
* Colours were checked in pairs in both themes: text at least 4.5:1, focus rings and field borders at least 3:1.
* Last audits: 2026-11-12 (WCAG) and 2026-11-25 (use on phones). This is an engineering audit, not a certification.

## What it works with

* **Browsers:** Chrome and Edge 120 or later, Safari 17.2 or later (including iPhone and iPad), Firefox 121 or later.
  Older browsers are asked to update.
* Keyboard-only use, browser zoom, light and dark themes, and reduced motion.
* Scanning by typing the code instead of using the camera, in the browser, or with a hand-held scanner that types like
  a keyboard.
* **iOS and Android apps** (iOS 17 and Android 9 or later) aren't in the app stores yet.

## Known limitations

* **Nobody who uses assistive technology has tested Magpie yet.** Screen readers (VoiceOver, NVDA, JAWS, TalkBack),
  voice control and switch access are untested by the people who use them, and automated checks catch only part of
  what they run into.
* **PDF exports** (labels, count sheets, purchase orders, pick sheets) aren't tagged, so screen readers can't follow
  their structure. The same data exports as CSV or Excel.
* **HTML emails** haven't been audited.
* **In the iOS and Android apps:** the scanner has no "type a code" option (use search instead), Android doesn't
  announce scan results to TalkBack, and text doesn't follow the phone's text size setting.
* Help articles and error messages haven't had a plain-language review.

## Report a barrier

Email **support@magpieinventory.com** with "Accessibility" in the subject, or open an issue with the
[Accessibility barrier](https://github.com/Bunker41-Inc/magpie-inventory/issues/new?template=accessibility.yml) form.
Issues are public, so leave out anything private. Tell us the page or screen, what you were trying to do, your device
and browser, and any assistive technology you use. Say if it's stopping you from doing your work.

For a copy of Magpie someone else runs, tell them. If the problem is in Magpie itself, tell us too.

Updated 2026-12-02.
