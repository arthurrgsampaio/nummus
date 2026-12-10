# Sprint 0 — Setup guide

Baseline consolidated 2026-12-10; actual tooling, device and guide compatibility remain to be verified. Do not install Xcode or XcodeGen on Windows; iOS compilation uses macOS CI. The Swift Windows toolchain is useful for study/core tests but optional for first IPA. No code yet in this documentation package.

## 1. Windows

PowerShell:

```powershell
git --version
code --version
```

If missing:

```powershell
winget install --id Git.Git -e
winget install --id Microsoft.VisualStudioCode -e
```

For Swift, use the official current Windows instructions for supported C++ build tools and Windows SDK: https://www.swift.org/install/windows/. Do not reinstall Visual Studio if the required workloads are already available. Install Swift and VS Code extension:

```powershell
winget install --id Swift.Toolchain -e --source winget
code --install-extension sswg.swift-lang
```

Reopen PowerShell (or the developer shell per official instructions):

```powershell
swift --version
swift package --version
```

If errors occur, save the non-sensitive output; CI can still validate first build. Optional: learn via https://www.swift.org/getting-started/ and https://developer.apple.com/tutorials/develop-in-swift/.

## 2. GitHub

Create a private `nummus` repo at https://github.com/new, description `Native iOS work and personal finance tracker`, README initialized, Swift .gitignore, no public license. Enable Actions, check billing/usage and set a spending control if available. Use a short-lived branch for changes. No credentials in source.

```powershell
git clone https://github.com/YOUR_USERNAME/nummus.git
cd nummus
code .
```

Extract the single Nummus initial baseline ZIP into the existing repository root (replace placeholder docs only; preserve .git, local configuration and any useful work). Remove old downloaded ZIPs from the working tree or keep them outside the repo. Open the folder in VS Code; install the official Codex extension if needed and sign in. Read START_HERE.md and docs/CODEX_START.md. Review first, then:

```powershell
git status
git add README.md CONTRIBUTING.md CHANGELOG.md AGENTS.md START_HERE.md .gitignore .editorconfig docs
git diff --cached --stat
git commit -m "docs: establish Nummus v1.0 baseline"
git push
```

Use normal GitHub authentication locally. If Git identity is not set, configure your preferred name and GitHub email/noreply email. Never send tokens or passwords in chat. Private repo URL alone does not grant assistant access; provide selected files/diffs or explicitly connect a supported tool later. Do not change visibility to public just for CI minutes.

## 3. iPhone / SideStore

Read official prerequisites and install guide: https://docs.sidestore.io/docs/installation/prerequisites.html and https://docs.sidestore.io/docs/installation/install.html. Install Apple iTunes/required device support on Windows (official guide prefers Apple direct installer; Apple Devices is a fallback), then iloader from the guide; LocalDevVPN on iPhone via official link in guide. Connect iPhone over USB, trust computer, use iloader to install SideStore following instructions for your iOS version. Enable developer app trust and Developer Mode as required; reboot prompts are normal. Connect LocalDevVPN, sign into SideStore using same Apple Account, refresh SideStore in My Apps. A separate development Apple Account is optional; use official downloads only and keep credentials/pairing files local. Verify refresh success. Free signatures expire around seven days; refresh is not guaranteed. LocalDevVPN is for installation/update/refresh, not normal use of Nummus. Do not remove apps with data without a backup.

## 4. Report readiness

Open Codex at the repository root and use [the bootstrap prompt](CODEX_START.md). Send non-sensitive output of `git --version`, `code --version`, `swift --version` (or explain skipped), the repository URL or confirmation of creation, and whether SideStore opens and refreshes successfully. No need to install additional packages or generate code yet.

## 5. Next: first build (not yet implemented)

Choose compatible pinned stable Xcode/Swift/macOS runner, proposed iOS 17+ and bundle ID `com.arthurrodrigues.nummus` subject to signing. Create core package, smoke tests, minimal SwiftUI app with local test persistence, XcodeGen YAML and workflows. Run core checks, trigger macOS build manually, download IPA, sign/install using SideStore. Test airplane mode, persistence after relaunch and update, refresh, local notifications. Document real results before release. CI quota varies; consult https://docs.github.com/en/actions/concepts/billing-and-usage and https://docs.github.com/en/actions/reference/runners/github-hosted-runners. No paid service assumed.
