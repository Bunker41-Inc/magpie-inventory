# Branches and releases

> Status: living document. Magpie uses gitflow (ADR-045): `main` is always the latest release, `develop` is where
> finished work collects, and a release moves `develop` to `main` with a version tag.

| Branch | From | Into | What it's for |
|---|---|---|---|
| `main` | | | The latest release. Tagged `vX.Y.Z`; magpieinventory.com deploys from it, and each tag publishes the image. Never committed to directly. |
| `develop` | `main` | | Finished work waiting for the next release. CI runs on every push. |
| `feature/<name>` | `develop` | `develop` | One change: a feature, a fix, a dependency update. |
| `release/X.Y.Z` | `develop` | `main` and `develop` | Getting a release ready: its changelog entry and last fixes, nothing new. |
| `hotfix/X.Y.Z` | `main` | `main` and `develop` | An urgent fix to the release that's running. |

Versions are [SemVer](https://semver.org): the major number changes when updating needs more than
`docker compose pull` (a setting to add, a step to take), the minor for new features, the patch for fixes.

## A change

```sh
git switch develop && git pull
git switch -c feature/count-photos
# … commits …
git push -u origin feature/count-photos   # open a pull request into develop, merge when CI passes
```

Merging locally works too: `git switch develop && git merge --no-ff feature/count-photos && git push`.

## A release

On `develop`, with CI passing:

```sh
git switch -c release/1.1.0 develop
# CHANGELOG.md: move "Unreleased" under "## 1.1.0 (YYYY-MM-DD)", then commit
git switch main && git merge --no-ff release/1.1.0 -m "Release 1.1.0"
git tag -a v1.1.0 -m "Magpie 1.1.0"
git switch develop && git merge --no-ff release/1.1.0 -m "Merge release/1.1.0 into develop"
git branch -d release/1.1.0
git push origin main develop v1.1.0
```

Pushing the tag runs `.github/workflows/release.yml`, which publishes `ghcr.io/bunker41-inc/magpie-inventory` tagged
`1.1.0`, `1.1`, `1` and `latest` (about half an hour: the ARM image is built under emulation). Self-hosted copies get
it with `docker compose pull && docker compose up -d`. Then deploy magpieinventory.com from `main`
(`bin/kamal deploy -d production`).

## A hotfix

```sh
git switch -c hotfix/1.1.1 main
# the fix, and its CHANGELOG.md entry
git switch main && git merge --no-ff hotfix/1.1.1 -m "Release 1.1.1"
git tag -a v1.1.1 -m "Magpie 1.1.1"
git switch develop && git merge --no-ff hotfix/1.1.1 -m "Merge hotfix/1.1.1 into develop"
git branch -d hotfix/1.1.1
git push origin main develop v1.1.1
```
