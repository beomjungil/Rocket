<p align="center">
  <img src="docs/rocket.png" width="128" height="128" alt="Rocket app icon">
</p>

<h1 align="center">Rocket</h1>

<p align="center">
  A macOS app launcher with a full-screen Launchpad grid and a compact Liquid Glass panel.
</p>

<p align="center">
  <a href="https://github.com/beomjungil/Rocket/releases/latest"><strong>Download for Mac</strong></a>
  · <a href="#quick-start">Quick start</a>
  · <a href="#report-an-issue">Report an issue</a>
</p>

<p align="center">macOS 26 or later · Apple silicon</p>

## Meet Rocket

Remember where an app lives but forgot its name? Open Rocket and go straight to the page or folder where you left it. If you know the name, start typing to narrow the grid as you go.

Choose **Full Screen** or **Compact** during setup or in **Settings → General → View Mode**. In Compact, click Rocket in the Dock to open a panel near its icon. Click an app to launch it, a small group to expand it, or the list button to browse all apps. If you enable a hot corner, the panel opens from that corner on the display you used.

In Full Screen, Rocket opens over your current workspace. As you pinch, the windows behind it blur and the icons move into place. Reverse the gesture halfway to return to your work. You can also open Rocket from the Dock or with **Control + Option + Space**.

- **Keep your apps in view.** Rocket updates both modes and search results when you add or remove an app in Applications.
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
| Turn pages in Full Screen | Drag horizontally across the grid or an icon |
| View all pages in Full Screen | ⌘ P |
| Open Settings | ⌘ , |
| Go back or dismiss | Esc |
| Quit while Rocket is open | ⌘ Q |

**If macOS also opens Apps**, turn off **Apps** in System Settings → Trackpad → More Gestures. Rocket leaves your system gesture settings alone. Trackpad support uses Apple's private MultitouchSupport framework and may vary across macOS releases.

## Organizing apps

- **Personalize apps.** Right-click an app in Full Screen and choose **Customize…** to set a display name, icon, or search aliases.
- **Manage your layout.** Open Settings → Manage to add smart folders or sync your layout and custom icons. For sync, select the same private iCloud Drive folder on each Mac.
- **Select multiple apps.** In Edit Apps, click apps to select them across pages. Drag a checked icon to move the selection, drop it onto another app to create a folder, or use Move to Page.
- **Hide apps.** Right-click an app and choose Hide. Hidden apps stay installed and disappear from Rocket searches. Restore them from Settings → Manage → Hidden Apps.
- **Add to the Dock.** Drag one app toward the screen edge where your Dock lives, then drop it into the Dock.
- **Group by Category.** Preview groups in Settings → Manage. Rocket groups loose apps with matching categories and keeps existing folders intact.
- **Back up your layout.** Save a JSON file from Settings → Manage. It contains app paths, folder names, grid dimensions and hidden apps. Restoring matches installed apps by path and appends newly installed apps. Close Settings and press **⌘ Z** to undo layout changes.

## Updates

Rocket 1.2.0 introduced [Sparkle](https://sparkle-project.org/) updates. If you use an older version, quit Rocket and install the latest DMG once. Open Rocket from Applications and press **⌘ ,**, then select **Rocket** to see the installed version and **Check for Updates…**.

Automatic checks and automatic installation are both off by default. Turn on automatic checks to receive update notifications. Enable automatic downloads and installation if you want Rocket to install updates when you quit. Turning off automatic checks also turns off automatic installation.

## Languages

Rocket follows the language macOS selects for the app. To choose a different one, open Rocket, press **⌘ ,**, and select **General → Language**. The change takes effect immediately and persists across launches. Choose **System Default** to follow macOS again. The language setting leaves app names, custom folder names, and system settings untouched.

## Report an issue

1. [Search existing issues](https://github.com/beomjungil/Rocket/issues?q=is%3Aissue) to see whether someone has reported the same problem. If you find a match, add any new details there.
2. [Open a new issue](https://github.com/beomjungil/Rocket/issues/new) and give it a short, specific title.
3. Include your Rocket version, macOS version, and Mac model. List the steps to reproduce the problem, what you expected, and what happened instead.

For gesture or animation issues, a short screen recording helps. Hide any personal information before uploading it.
