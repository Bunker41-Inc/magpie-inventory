# Contributing

Thanks for wanting to help. Magpie is open source ([AGPL-3.0](LICENSE)) and made by Bunker41 Inc.

## Pull requests aren't accepted yet

Pull requests from outside the project aren't accepted at the moment. When they are, contributors will be asked to
sign a contributor agreement first. Until then, issues are the way to help.

## What helps now

* **Bugs:** open an issue with the **Bug report** form. Say which version (the footer of the sign-in pages shows it, and
  so does `/releases`), whether it's magpieinventory.com or your own copy, and how to make it happen.
* **Ideas:** open an issue with the **Feature request** form. Start with what you're trying to get done and what gets in
  the way, before the solution.
* **Accessibility barriers:** the **Accessibility barrier** form, or by email ([ACCESSIBILITY.md](ACCESSIBILITY.md)).
* **Mistakes in the docs or Help** are bugs too.
* **Security problems never go in an issue.** Email them, as [SECURITY.md](SECURITY.md) says.
* **Your account on magpieinventory.com** (billing, your data, access): use **Send feedback** in the app or email
  support@magpieinventory.com. Issues are public.

## Running it yourself

[README.md](README.md#getting-started) has the setup. Before sending anything, the checks CI runs:

```sh
bin/rails test                 # unit + integration
bin/rails test:system          # browser tests, including the accessibility crawl
bin/rubocop && bin/brakeman --no-pager
```

## How changes are made

For anyone reading along or keeping a fork:

* Branches follow gitflow: `feature/*` from `develop`, releases and hotfixes into `main` with a version tag
  ([docs/RELEASING.md](docs/RELEASING.md)).
* A change that people running a copy will notice gets a line under "Unreleased" in [CHANGELOG.md](CHANGELOG.md).
* Tests come with the change. New screens have to pass the accessibility crawl
  ([docs/ACCESSIBILITY.md](docs/ACCESSIBILITY.md) §6).
* Design decisions are recorded in [docs/DECISIONS.md](docs/DECISIONS.md).

## Code of conduct

Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).
