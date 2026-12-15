# Branches and releases

> Status: living document. Magpie uses gitflow (ADR-045): `main` is always the latest release, `develop` is where
> finished work collects, and a release moves `develop` to `main` with a version tag. Rulesets on GitHub enforce it.

| Branch | From | Into | What it's for |
|---|---|---|---|
| `main` | | | The latest release. Tagged `vX.Y.Z`; magpieinventory.com deploys from it, and each tag publishes the image. |
| `develop` | `main` | | Finished work waiting for the next release. |
| `feature/<name>` | `develop` | `develop` | One change: a feature, a fix, a dependency update. |
| `release/X.Y.Z` | `develop` | `main`, then `develop` | Getting a release ready: its changelog entry and last fixes, nothing new. |
| `hotfix/X.Y.Z` | `main` | `main`, then `develop` | An urgent fix to the release that's running. |

Versions are [SemVer](https://semver.org): the major number changes when updating needs more than
`docker compose pull` (a setting to add, a step to take), the minor for new features, the patch for fixes.

## The rules on GitHub

Repository rulesets (Settings › Rules) hold everyone to this, the maintainers included:

* **`main` and `develop`** change only through pull requests, merged as merge commits once CI passes (`scan_ruby`,
  `scan_js`, `lint`, `self-hosting`, `test`, `system-test`). Nobody pushes to them directly, force-pushes or deletes
  them. No review is required, so a maintainer can merge their own pull request; an admin can override a failing check
  inside a pull request, for emergencies.
* **`main`** also requires the `gitflow` check (`.github/workflows/gitflow.yml`): only `release/*` and `hotfix/*`
  branches go into it.
* **Version tags** (`v*`) can only be created, moved or deleted by an admin, since each one publishes the image.

Auto-merge is on: `gh pr merge --auto` merges a pull request as soon as its checks pass.

## A change

```sh
git switch develop && git pull
git switch -c feature/count-photos
# … commits …
git push -u origin feature/count-photos
gh pr create --base develop --fill
gh pr merge --auto --merge --delete-branch
```

## A release

With `develop` where you want it:

```sh
git switch develop && git pull
git switch -c release/1.1.0
# CHANGELOG.md: move "Unreleased" under "## 1.1.0 (YYYY-MM-DD)"; VERSION: 1.1.0; then commit
git push -u origin release/1.1.0
gh pr create --base main --title "Release 1.1.0" --fill
gh pr merge --auto --merge             # keep the branch: it goes into develop next

# Once it's merged:
git switch main && git pull
git tag -a v1.1.0 -m "Magpie 1.1.0" && git push origin v1.1.0
gh release create v1.1.0 --verify-tag --title "Magpie 1.1.0" --notes "$(ruby script/release_notes.rb 1.1.0)"
gh pr create --base develop --head release/1.1.0 --title "Merge release/1.1.0 into develop" --fill
gh pr merge release/1.1.0 --auto --merge --delete-branch
```

`VERSION` is the version the app shows (at the foot of Help, and on What's new at `/releases`, which lists
CHANGELOG.md's releases). A test fails if it isn't CHANGELOG.md's newest release, and the release workflow refuses a
tag that isn't `v` and `VERSION`.

The GitHub Release puts the changelog entry on the repository's Releases page, where people and directories of open
source software look for one; publishing it builds nothing. Every version since 1.0.0 has one.

Pushing the tag runs `.github/workflows/release.yml`, which publishes `ghcr.io/bunker41-inc/magpie-inventory` tagged
`1.1.0`, `1.1`, `1` and `latest` (about half an hour: the ARM image is built under emulation). Self-hosted copies get
it with `docker compose pull && docker compose up -d`. Then deploy magpieinventory.com from `main`
(`bin/kamal deploy -d production`).

## A hotfix

The same as a release, starting from `main`:

```sh
git switch main && git pull
git switch -c hotfix/1.1.1
# the fix, its CHANGELOG.md entry ("## 1.1.1 (YYYY-MM-DD)"), and VERSION: 1.1.1
git push -u origin hotfix/1.1.1
gh pr create --base main --title "Release 1.1.1" --fill
gh pr merge --auto --merge
# once merged: tag v1.1.1 on main and push it, create its GitHub Release, then the pull request from hotfix/1.1.1
# into develop, as above
```
