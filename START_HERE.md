# Nummus — start here

The repository contains the consolidated v1.0 specification and the initial Sprint 0 implementation. See [the roadmap](docs/ROADMAP.md) for current validation status.

## 1. Prepare repository

- Work in a local checkout of the private repository. Inspect `git status` before editing or starting a branch.
- Keep personal financial records and signing material outside the repository.
- Open `docs/design/source/gallery.html` in a browser to view the offline design gallery. See [index](docs/design/references/INDEX.md).

## 2. Open Codex

Open the repository folder in VS Code. Use [AGENTS.md](AGENTS.md) for repository instructions and the roadmap for the current milestone. The [bootstrap prompt](docs/CODEX_START.md) records the first audit request.

## 3. Run and validate

Follow [Setup](docs/SETUP.md) for the Windows core tests, macOS CI build and SideStore validation. Local Swift is optional for the first IPA.

## 4. Definition of first success

Build a native minimal Nummus app and portable domain package; pass actual tests; generate IPA; install/refresh/update on physical iPhone; verify offline launch and preservation of a synthetic persistent value. Do not begin implementing every module at once. See [roadmap](docs/ROADMAP.md).

See [baseline review](docs/BASELINE_REVIEW.md) for what changed and outstanding technical decisions.
