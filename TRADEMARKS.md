# Trademarks

The code in this repository is under the GNU Affero General Public License, version 3 ([LICENSE](LICENSE)). That
license covers the code.
It doesn't grant any right to the Magpie name, the magpie logo or the app icon, which identify the hosted service
Bunker41 Inc. runs at magpieinventory.com.

* **A fork or modified version you publish** needs a name of its own and its own artwork. Replace the files in
  `app/assets/images/brand` and `design/brand`, and set the names in `config/brand.yml` or the `BRAND_*` variables:
  every name the app shows follows them (pages, emails, PDFs, the PWA manifest and the native apps'
  configuration endpoints).
* **A copy you run** names its provider in its emails, footer, Terms and Privacy Policy. Set `BRAND_LEGAL_ENTITY`,
  `BRAND_MAKER` and the other `BRAND_*` variables to yours, so they don't name Bunker41 Inc.
  (`docs/DEPLOYMENT.md` §2).
* Saying your project is based on Magpie, with a link here, is fine.

Questions: support@magpieinventory.com.
