# Nummus — start here

This is the single consolidated initial repository baseline. It replaces both earlier documentation/reference ZIPs; it is not an installer or a compiled app. No app implementation exists in this package.

## 1. Prepare repository

- Keep your existing private Git repository and its hidden `.git/` directory. Do not delete `.git` or reset unrelated work. If in doubt, inspect `git status` and make a backup first.
- Extract the **contents** of this archive into the repository root, not an extra nested folder. It should contain `AGENTS.md`, `README.md`, `START_HERE.md`, `.gitignore`, `.editorconfig` and `docs/` alongside `.git/`.
- Do not commit the downloaded ZIP itself. The visual references are intended to be tracked, not ignored; no private financial records belong here.
- Open `docs/design/source/gallery.html` in a browser to view the offline design gallery. See [index](docs/design/references/INDEX.md).

## 2. Open Codex

Open the repository folder in VS Code; install the official Codex extension if needed and sign in. Use [the bootstrap prompt](docs/CODEX_START.md) as your first message. Codex should audit the actual workspace, verify prerequisites and propose Sprint 0 before application code. The repository documents preserve the context for later sessions.

## 3. Setup and commit

Follow [setup](docs/SETUP.md). Git and VS Code are required for the proposed workflow; local Swift is useful but not a blocker for the first macOS build. SideStore/device validation can run in parallel. Use the existing GitHub repository; keep it private. After review, commit the baseline with `docs: establish Nummus v1.0 baseline`. No action in this archive automatically commits, pushes, installs software or changes billing.

## 4. Definition of first success

Build a native minimal Nummus app and portable domain package; pass actual tests; generate IPA; install/refresh/update on physical iPhone; verify offline launch and preservation of a synthetic persistent value. Do not begin implementing every module at once. See [roadmap](docs/ROADMAP.md).

See [baseline review](docs/BASELINE_REVIEW.md) for what changed and outstanding technical decisions.
