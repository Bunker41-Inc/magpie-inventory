# Changelog

What changed in each release of Magpie (docs/RELEASING.md). Updating a self-hosted copy:
`docker compose pull && docker compose up -d`.

## Unreleased

## 1.0.0 (2026-11-30)

The first public release, open source under the AGPL-3.0.

* Inventory counting for teams with stock in more than one place: several people count at once, also without signal;
  differences are reviewed before stock changes; each count records how accurate the records were.
* Around counting: items, places, stock movements, labels, approvals, check-outs, jobs, purchase orders, pick lists,
  alerts, reports, imports (including Sortly and Trakr exports), an API and webhooks. On the web and as an
  installable app; the iOS and Android shells in `native/` aren't in the app stores yet.
* Run your own copy with Docker (`self-hosting/install.sh`, docs/SELF_HOSTING.md): automatic HTTPS, nightly backups,
  images for Intel/AMD and ARM. A copy opens on sign-in, and after its first account people join by invitation.
