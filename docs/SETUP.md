# Sprint 0 — Setup guide

The Sprint 0 source and workflows are in the repository. See the [roadmap](ROADMAP.md) for verified results. iOS compilation uses macOS CI. The Windows Swift toolchain is optional for building the IPA.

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
swift test --package-path Packages/NummusCore
```

If the compiler cannot find `stdlib.h`, check the MSVC C++ build tools and Windows SDK listed in the [Swift installation instructions](https://www.swift.org/install/windows/manual/). Record the error and use the Linux CI job for the portable tests while Windows setup is incomplete.

## 2. GitHub

The source repository is public. Standard GitHub-hosted runners are available under the [public repository policy](https://docs.github.com/en/actions/concepts/billing-and-usage). The project uses manual workflows. For a quick hosted package check, run **CI** with **Run the portable package and formatting checks only** enabled. Run `python scripts/check-localization.py` locally to check UTF-8 string catalogs.

Treat Git history, pull requests, workflow logs and uploaded artifacts as public. Keep databases, exports, credentials, signing files and personal device captures local. Review new public content and use synthetic fixtures. The IPA workflow remains available from the default branch and uploads only the unsigned IPA.

## 3. Build and download the unsigned IPA

The workflows use Swift 6.4.3 on Linux for portable tests and formatting, and Xcode 26.6 on `macos-26` for the iOS simulator and device builds. The macOS jobs install and verify XcodeGen 2.49.0 and generate `Nummus.xcodeproj` from `project.yml`. The app targets iOS 17 and later. Its source bundle identifier is `com.arthurrodrigues.nummus`.

After local checks, run **Build SideStore IPA** once from the integrated branch in the Actions tab. This runs the portable and simulator tests for that revision before packaging. The equivalent CLI commands are below. Replace `<run-id>` with the ID of the completed run.

```powershell
gh workflow run ipa.yml --ref <integrated-branch>
gh run list --workflow ipa.yml --limit 5
gh run watch <run-id> --exit-status
gh run download <run-id> --pattern 'Nummus-unsigned-ipa-*' --dir build
```

The artifact contains `Nummus.ipa` with `Payload/Nummus.app`. The local signing tool signs the IPA during installation. A new workflow dispatch gives the update a higher build number. Rerunning the same workflow run preserves its build number.

## 4. Set up local signing on iPhone

### iLoader over USB

Connect the iPhone to Windows over USB, select the device in [iLoader](https://github.com/nab138/iloader#how-to-use), and import the Nummus IPA using a free Apple Account. The phone can use mobile data for this USB workflow. For an in-place update or re-signing test, import the IPA over the existing installation using the same account and bundle identifier. Verify that the counter survives. Build 1 was installed through this route.

### Sideloadly alternative

For Sideloadly on Windows, install the Apple components linked by the [official installer](https://sideloadly.io/), connect the phone over USB and enable Wi-Fi syncing in iTunes. Import the IPA in Sideloadly, enable automatic refresh and sign with a free Apple Account. The background process can attempt refresh when the phone is reachable over Wi-Fi or USB. Use the same signing account and bundle identifier for updates. See the [Sideloadly guide](https://sideloadly.io/faq.html).

### SideStore alternative

Follow the current [SideStore prerequisites](https://docs.sidestore.io/docs/installation/prerequisites.html) and [installation guide](https://docs.sidestore.io/docs/installation/install.html) for the installed iOS version. On Windows, use the device support and iloader downloads linked by the guide. Follow the prompts for trust and Developer Mode, connect LocalDevVPN and confirm that SideStore can refresh itself from My Apps. Free signatures typically require refresh within seven days. The device checklist verifies offline use while the signature is valid.

## Weekly backup and reinstall

In Settings, open Backup and restore, then Weekly backup. Choose a private folder in Files outside Nummus, such as a personal iCloud Drive folder. Confirm the last successful backup before relying on it. The app replaces `Nummus weekly backup.json` in that folder. The weekly file is unencrypted and contains app records. The manual encrypted export remains available. iOS controls when background execution runs. Reopening Nummus retries an overdue backup with no additional export step.

After reinstalling, open Backup and restore, select the weekly file from Files, review its contents and queue the restore. Completely close and reopen Nummus to apply it, then choose a backup folder again for future runs.

## 5. Verify the Sprint 0 release

1. Import the IPA into your chosen signing tool and install it. Open Nummus and verify that the counter starts at zero on first install. Increment twice and record the value.
2. With Wi-Fi and cellular data off, close and reopen Nummus. Verify the saved value, increment again and reopen to verify that offline writes persist.
3. Reconnect the phone and renew the signature using the same build and signing identity. With iLoader, test importing the same IPA over USB. Reopen Nummus to check the counter.
4. Dispatch a second IPA build. Install it over the first using the same signing identity and bundle identifier, with the original app still installed. Verify the higher build number and confirm the counter still matches after relaunch in airplane mode.
5. In airplane mode, tap **Send test notification**, grant permission and return to the Home Screen within ten seconds. Confirm delivery. Check the Home Screen icon, both app appearances, a large accessibility text size, VoiceOver order and labels, and safe areas.
6. Record the CI run links, build numbers, iOS version, effective signing identity verification and device test outcomes in the [roadmap](ROADMAP.md). Keep account identifiers and signing credentials out of the report.

Tag `v0.0.1` after the release gates pass.
