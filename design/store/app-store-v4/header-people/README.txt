MAGPIE — PEOPLE AT WORK / TWO APP STORE HEADER FORMATS

UPLOAD FILES
magpie-people-header-3840x1646.png — dedicated 21:9 product page header.
magpie-people-header-5244x2950.png — 16:9 universal asset.
Both are opaque RGB PNGs, 8-bit, with no alpha channel.

COMPOSITION
The universal version is separately composed on a taller canvas. The people
and branding remain central, with teal atmospheric space around the artwork.
It is not a stretched copy of the wide header.

SAFE AREAS (x, y, width, height)
3840 × 1646: 1097, 493, 1646, 661.
5244 × 2950: 1921, 660, 1402, 962.
Branding bounds were checked programmatically. All three faces were visually
checked inside each safe area. Preview in App Store Connect before submission.

PREVIEWS
preview-[dimensions].png — review images; upload the full-size files above.
safe-area-preview-[dimensions].png — annotated guides; do not upload.
preview.png and safe-area-preview.png retain the earlier wide references.

EDITABLE SOURCE
source/header.html: original layout; add ?size=universal for the larger format.
Add &guides (or ?guides for the wide format) to see the safe area.
source/export.js: exports both formats using the artwork server on port 4175.
source/background.png: existing generated campaign scene, reused in both.
source/generation-prompts.txt: original image-generation provenance.

The people are AI-generated fictional campaign subjects, not customer photos
or testimonials. No application code changed. Nothing uploaded.

APPLE REFERENCE
https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications
