<p align="center">
  <img src="docs/rocket.png" width="128" height="128" alt="Rocket app icon">
</p>

<h1 align="center">Rocket</h1>

<p align="center">
  A full-screen app launcher that brings the familiar Launchpad grid back to macOS.
</p>

<p align="center">
  <a href="https://github.com/beomjungil/Rocket/releases/latest"><strong>Download for Mac</strong></a>
  · <a href="#quick-start">Quick start</a>
  · <a href="#contributing">Contribute</a>
</p>

<p align="center">macOS 26 or later · Apple silicon</p>

## Meet Rocket

Remember where an app lives but forgot its name? Open Rocket and go straight to the page or folder where you left it. If you know the name, start typing to narrow the grid as you go.

Rocket opens over your current workspace. As you pinch, the windows behind it blur and the icons move into place. Reverse the gesture halfway to return to your work. You can also open Rocket from the Dock or with **Control + Option + Space**.

- **Make the grid yours.** Choose 4–12 columns and 3–8 rows, arrange apps across pages, and group them in folders.
- **Edit in place.** Press and hold an icon to rearrange apps. Drag one app onto another to create a folder.
- **Review before removing.** Right-click an app and choose **Uninstall** to review related files. Select what to move to the Trash before confirming.
- **Choose a Dock icon.** Pick one of three designs in Settings. Rocket saves your choice to the app in Finder so it stays visible after you quit.

## Quick start

1. Download the DMG from the [latest release](https://github.com/beomjungil/Rocket/releases/latest). Check the release notes for signing and notarization details.
2. Open the disk image and drag **Rocket** to **Applications**. Eject the disk image.
3. Drag Rocket from Applications to your Dock, then click it to open the launcher.

When you dismiss the grid, Rocket stays available for the shortcut and trackpad gesture. It stays out of the app switcher and doesn't show a running indicator in the Dock.

| Action | Shortcut or gesture |
| --- | --- |
| Open or dismiss Rocket | ⌃ ⌥ Space |
| Open with the trackpad | Pinch your thumb and three fingers together |
| Dismiss with the trackpad | Spread your thumb and three fingers apart |
| Search | Start typing |
| Launch the selected app or only result | Return |
| View all pages | ⌘ P |
| Open Settings | ⌘ , |
| Go back or dismiss | Esc |
| Quit while Rocket is open | ⌘ Q |

**If macOS also opens Apps**, turn off **Apps** in System Settings → Trackpad → More Gestures. Rocket leaves your system gesture settings alone. Trackpad support uses Apple's private MultitouchSupport framework and may vary across macOS releases.

## Organizing apps

- **Select multiple apps.** In Edit Apps, click apps to select them across pages. Drag a checked icon to move the selection, drop it onto another app to create a folder, or use Move to Page.
- **Hide apps.** Right-click an app and choose Hide. Hidden apps stay installed and disappear from Rocket searches. Restore them from Settings → Grid → Hidden Apps.
- **Add to the Dock.** Drag one app toward the screen edge where your Dock lives, then drop it into the Dock.
- **Group by Category.** Preview groups in Settings → Grid. Rocket groups loose apps with matching categories and keeps existing folders intact.
- **Back up your layout.** Save a JSON file from Settings → Grid. It contains app paths, folder names, grid dimensions and hidden apps. Restoring matches installed apps by path and appends newly installed apps. Close Settings and press **⌘ Z** to undo layout changes.

## Updates

Rocket 1.2.0 introduced [Sparkle](https://sparkle-project.org/) updates. If you use an older version, quit Rocket and install the latest DMG once. Open Rocket from Applications and press **⌘ ,** to see the installed version and **Check for Updates…**.

Automatic checks and automatic installation are both off by default. Turn on automatic checks to receive update notifications. Enable automatic downloads and installation if you want Rocket to install updates when you quit. Turning off automatic checks also turns off automatic installation.

## Languages

Rocket follows the language macOS selects for the app. To choose a different one, open Rocket, press **⌘ ,**, and select **Language**. The change takes effect immediately and persists across launches. Choose **System Default** to follow macOS again. The language setting leaves app names, custom folder names, and system settings untouched.

## Contributing

[Report a bug](https://github.com/beomjungil/Rocket/issues/new) with your macOS version, Mac model, steps to reproduce, and what you expected to happen. For animation issues, a short recording helps. Crop or hide personal information first.

### Run a local build

You'll need Xcode with Swift 6.2 or later and the macOS 26 SDK or later. Fork the repository, then replace YOUR-USERNAME with your GitHub username.

```sh
git clone https://github.com/YOUR-USERNAME/Rocket.git
cd Rocket
git switch -c improve-folder-navigation
swift test
./build.sh
open Rocket.app
```

Quit any installed copy before opening the local build. Both builds share preferences and the global shortcut. Swift Package Manager downloads the pinned Sparkle framework. The build script signs the app locally, so development doesn't require a Developer ID certificate.

### Find your way around

| Area | Start here |
| --- | --- |
| Dock activation, window focus, and transitions | [main.swift](Sources/Rocket/main.swift) and [OpeningFocus.swift](Sources/Rocket/OpeningFocus.swift) |
| Grid, folders, and search | [Grid.swift](Sources/Rocket/Grid.swift), [Screen.swift](Sources/Rocket/Screen.swift), and [State.swift](Sources/Rocket/State.swift) |
| Trackpad gestures | [Pinch.swift](Sources/Rocket/Pinch.swift) |
| App discovery and removal | [Library.swift](Sources/Rocket/Library.swift) and [Cleaner.swift](Sources/Rocket/Cleaner.swift) |

### Improve a translation

Find your language in [Localizations](Localizations) and edit the values in `Localizable.strings`. Keep the English keys, line breaks, and `%@` placeholders intact. If you add a new string, include it in every language and run `swift test` to check coverage. Use `./build.sh` to package the translations, then verify the change in Rocket.

### Submit a pull request

1. Keep the change focused. Add a regression test in [RocketTests](Tests/RocketTests/RocketTests.swift) when fixing a bug.
2. Run `swift test` and try the affected workflow in the built app. For focus changes, test both a cold launch and repeated Dock clicks. For gesture changes, reverse a pinch midway and check that the grid follows your fingers.
3. Open a pull request against `main`. Describe the user-visible change, link any related issue, and list what you tested. Include before-and-after screenshots or a recording for visual changes.

<details>
<summary>Packaging a release</summary>

Install [uv](https://docs.astral.sh/uv/). Set `SIGN_IDENTITY` to your Developer ID Application identity and `NOTARY_PROFILE` to the name of a notarytool Keychain profile. Run `./scripts/release.sh` on Apple silicon to build and sign the DMG, submit it to Apple, staple the ticket, and verify the image. The release script also needs the Sparkle signing key in Keychain under the bundle identifier. Without a notarization profile, it produces a signed, unnotarized image only.

For each update, increment both version fields in `build.sh`. Publish the final DMG and signed `.build/appcast.xml` together in the latest GitHub release, tagged `v<short version>`. Keep both asset names intact. The app checks the signature of the feed and the archive before extraction. Forks should use their own feed URL, bundle identifier and public key.

</details>
