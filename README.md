<p align="center">
  <img src="Sources/macMender/Resources/Brand/MacMenderAppIcon.png" width="120" alt="macMender icon">
</p>
<h1 align="center">macMender</h1>
<p align="center">
  <strong>Switch windows, capture your screen and keep an eye on your Mac.</strong><br>
  One menu bar app with searchable clipboard history, live system stats and per-app volume controls.
</p>
<p align="center">
  <a href="https://github.com/0hmslice/macMender/releases/latest"><img src="https://img.shields.io/github/v/release/0hmslice/macMender?label=download&color=2f6fed" alt="Latest release"></a>
  <a href="https://github.com/0hmslice/macMender/actions/workflows/ci.yml"><img src="https://github.com/0hmslice/macMender/actions/workflows/ci.yml/badge.svg" alt="macOS checks"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black" alt="macOS 26 or newer">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>
<p align="center">
  <a href="https://github.com/0hmslice/macMender/releases/latest"><strong>Download</strong></a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#shortcuts">Shortcuts</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#questions">Questions</a> ·
  <a href="#build-from-source">Build</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/v0.30.0/dock-preview-dark.png">
    <img src=".github/assets/v0.30.0/dock-preview-light.png" alt="A Dock preview showing three TextEdit windows, with close, minimize, and full screen buttons on the one under the pointer and Hide and Quit in the header">
  </picture>
</p>

<p align="center">Free and open source. No account, no analytics, no subscription.</p>

> [!NOTE]
> **New in v0.32.0** — Mark up a screenshot before sharing it, search text inside copied images, customize live menu bar graphs and review files for cleanup. [Release notes](https://github.com/0hmslice/macMender/releases/tag/v0.32.0)

## Features

### Two ways to get things done from the menu bar

<table>
  <tr>
    <td width="55%" valign="top"><img src=".github/assets/v0.31.0/quick-controls.png" alt="Quick Controls with Launcher and Clipboard first, four feature switches, window arrangement buttons, Keep Awake, Settings and Quit"></td>
    <td width="45%" valign="top"><img src=".github/assets/v0.31.0/control-panel.png" alt="The control panel with Wi-Fi, Bluetooth, battery, Keep Awake, display brightness, sound and four round controls"></td>
  </tr>
  <tr>
    <td valign="top"><strong>Click the M for Quick Controls</strong><br>Open the launcher or clipboard, switch features on and off, arrange the front window, or keep your Mac awake. Settings and Quit sit just below the tiles.</td>
    <td valign="top"><strong>Click the status icons for the control panel</strong><br>Turn on the Wi-Fi, sound and battery group in <strong>Settings → Menu Bar</strong>. Click it to open your controls, or scroll over the speaker to change the volume.</td>
  </tr>
</table>

Both panels expand from the icon you clicked. The tiles settle into place row by row, even after you rearrange them. With **Reduce Motion** enabled, the controls appear in place.

### System Stats and Cleaning

<table>
  <tr>
    <td width="50%"><img src=".github/assets/v0.32.0/stats.png" alt="System Stats with a live preview, colour controls and nine menu bar styles"></td>
    <td width="50%"><img src=".github/assets/v0.32.0/cleaning.png" alt="Cleaning after a cache scan with the reviewable size and skipped items"></td>
  </tr>
</table>

Cleaning and optional extended sensor readings use [Mole](https://github.com/tw93/Mole). Install it with `brew install mole` if needed. macMender looks for `mo` in the Homebrew locations and `~/.local/bin`.

- **System Stats** — Click a menu bar reading, or click the M and select **Stats**. Select a tile to see its history and details. Use the sliders button to open **System Stats** settings. Choose the order, visibility, refresh interval and menu bar style for each reading. In **Menu bar appearance**, choose **All readings** or a single reading and hover to preview Numbers, Value, Icon, Line, Area, Bars, Ring, Gauge or Meter. Choose monochrome, accent, by reading, by usage or a custom colour. Two-tone transfer rates distinguish reads from writes and uploads from downloads. **Classic Stats** places watts, CPU, GPU, RAM, disk (bytes/s) and network (bits/s) beside the M in monochrome. The dashboard keeps 30 to 1,200 readings in memory while monitoring runs.
- **Hardware** — Check CPU activity by core, GPU activity, memory pressure and swap, free disk space, battery condition, power, voltage and available thermal zones. CPU and GPU temperatures average the supported sensors. Fan speed is read-only and the tile hides when no fan reports a speed. Readings depend on hardware and macOS. Native monitoring is the default. The optional Mole monitor can request Finder access for disk capacity.
- **Network** — View upload and download rates and session totals by interface. Optionally enter an HTTPS host and click **Apply** to measure response time. While network details are open, that host receives a HEAD request every ten seconds and can see your IP address. No host is set by default.
- **Customization** — Add world clocks, select a volume or sensor, group processes by name and choose CPU or memory sorting. Optional notifications cover sustained CPU, GPU, memory, storage and CPU temperature thresholds and low battery. Monitoring runs while visible, while a menu bar reading is enabled, or while alerts are enabled. Pausing macMender stops monitoring.
- **Cleaning** — Open **Cleaning** and choose **Scan All** or scan app caches, logs, Xcode builds or installers individually with `mo analyze --json`. The folder cards keep each scan’s reviewable size. Expand the skipped list to see items Mole couldn’t fully read. Downloads access is only needed for the Installers scan. Reveal items in Finder, check the ones you want, then review the full selection before moving anything to Trash. Selecting a folder includes its contents. The separate **Mole Cleanup Preview** runs `mo clean --dry-run` and updates Mole’s preview file. It never runs a full cleanup or empties the Trash.

### See every window from the Dock

Rest the pointer on a Dock icon to see all of that app's windows, live, including minimized ones and those on other Spaces.

- **Act without switching.** Close, minimize, or go full screen from the preview. Hide or quit the app from its header.
- **Peek first.** Rest on a preview to see that window at full size, in place.
- **Arrange.** Right-click a preview to send the window to half the screen, the center, or the next display.
- **Drop into the right window.** Drag a file onto a Dock icon, then rest on a preview to bring that window forward.

### Arrange your controls and mix audio

<table>
  <tr>
    <td width="50%" valign="top"><img src=".github/assets/v0.30.0/edit-controls.png" alt="Editing the control panel with buttons to resize, remove and add controls"></td>
    <td width="50%" valign="top"><img src=".github/assets/v0.30.0/app-volumes.png" alt="The Sound control with separate sliders for the Mac and two apps"><br><br><strong>A volume for every app</strong><br>Open Sound to turn the music down without touching the call. Your Mac's volume stays on top, and each app playing audio gets its own slider.<br><br><strong>Choose what goes where</strong><br>Click Edit Controls to add, remove, resize or drag tiles. Put the launcher, clipboard or lock screen next to Wi-Fi and Bluetooth.</td>
  </tr>
</table>

### Switch windows, not just apps

<p align="center">
  <img src=".github/assets/v0.30.0/switcher.png" width="720" alt="The window switcher: four windows as cards on a glass panel, the selected one outlined, with close and minimize buttons">
</p>

Hold **⌥** and press **Tab** to see every open window, then release to switch. Press **W** to close the selected window or **M** to minimize it without leaving the switcher.

### Open anything, paste anything

<table>
  <tr>
    <td width="58%" valign="top"><img src=".github/assets/v0.30.0/launcher.png" alt="The launcher showing window commands that match the word half"></td>
    <td width="42%" valign="top"><img src=".github/assets/v0.32.0/clipboard.png" alt="The clipboard panel with recent and pinned entries"></td>
  </tr>
  <tr>
    <td valign="top"><strong>Launcher</strong> · ⌃ ⇧ Space<br>Type part of an app's name or its initials. Sums, web addresses, and window commands work too. Prefer ⌘ Space? Settings show you how to swap it with Spotlight.</td>
    <td valign="top"><strong>Clipboard history</strong> · ⌃ ⇧ V<br>Search formatted text, links, files and images, including words in screenshots. Pin, preview with ⌘Y, copy with ⌘C or paste as text with ⌥Return. Off until you turn it on.</td>
  </tr>
</table>

### Take a snip with Quick Capture

Open **Settings → Quick Capture** to enable the snipping tool. Choose your shortcut, starting mode, first markup tool, Return key action and PNG folder. Click **Take a Snip** to try it. Each capture opens in a centred editor where you can draw, add text, blur an area or cover private details before copying or saving.

Choose an area, a window, one display or all displays. The editor lets you **Copy**, **Save** or **Copy & Save**. Press Escape to cancel. Use an opaque cover for sensitive information since blur can leave details recognizable.

<p align="center"><img src=".github/assets/v0.32.0/capture.png" width="720" alt="Quick Capture in the welcome tour with a custom Shift Command S shortcut and a choice of capture modes and Return actions"></p>

### Snap windows into place

| Press | The window in front |
| :-- | :-- |
| **⌃ ⌥ ←** or **⌃ ⌥ →** | Fills the left or right half. Snap Assist then offers your other windows for the other side. |
| **⌃ ⌥ ↑** | Fills the screen |
| **⌃ ⌥ ↓** | Goes back to where it was |

The launcher adds quarters, top and bottom halves, and center.

### Choose your glass

<p align="center">
  <img src=".github/assets/v0.30.0/liquid-glass.jpg" alt="The control panel over the same colourful background three times, with clear, half tinted, and fully tinted Liquid Glass">
</p>
<p align="center"><em>Clear, half tinted, and fully tinted</em></p>

On macOS 27, use the **Liquid Glass** slider in **Settings → General** to let more of your desktop through or darken the glass for easier reading. It adjusts both menu bar panels, the sidebar, Dock previews, the switcher, the launcher and clipboard history.

### And the small things

- **Better scrolling.** Give a wheel mouse the glide of a trackpad. Scroll each in its own direction, with exceptions for individual apps.
- **Middle click.** Tap the trackpad with three fingers to open links in new tabs and close tabs.
- **Keep Awake.** Stop your Mac sleeping for 15 minutes to 2 hours, or until you say so.
- **Profiles.** Keep different setups and switch between them.

<details>
<summary><strong>More screenshots</strong></summary>
<br>
<table>
  <tr>
    <td width="50%"><img src=".github/assets/v0.32.0/welcome.png" alt="The first page of the welcome tour, with the macMender icon surrounded by its features"></td>
    <td width="50%"><img src=".github/assets/v0.32.0/menu-bar.png" alt="Menu Bar settings with compact status icons and a spacing slider"></td>
  </tr>
  <tr>
    <td><img src=".github/assets/v0.32.0/dock-previews.png" alt="Dock Previews settings with preview size and timing sliders"></td>
    <td><img src=".github/assets/v0.32.0/window-switcher.png" alt="Window Switcher settings with shortcut, layout, and thumbnail size"></td>
  </tr>
  <tr>
    <td><img src=".github/assets/v0.32.0/mouse-trackpad.png" alt="Mouse and Trackpad settings with smoothing sliders and a response preview"></td>
    <td><img src=".github/assets/v0.32.0/general.png" alt="General settings with the Liquid Glass slider and a live sample"></td>
  </tr>
</table>
<p align="center"><img src=".github/assets/v0.32.0/overview.png" width="720" alt="Overview showing each feature with its status and a switch"></p>
</details>

## Install

You need **an Apple silicon Mac with macOS 26 or newer**.

1. Download the ZIP from [the latest release](https://github.com/0hmslice/macMender/releases/latest) and unzip it.
2. Move **macMender.app** to **Applications** and open it.
3. Use the animated welcome tour to choose features, set up Quick Capture and System Stats, and try a read-only Mole cache scan. Click the dots to jump between chapters. Replay it from **General → Welcome tour → Show Again**.

> [!IMPORTANT]
> macMender is signed but **not notarized by Apple**, so macOS may block it the first time. If it does, open **System Settings → Privacy & Security** and choose **Open Anyway**.

To update, quit macMender and replace the app in Applications. Your settings are kept.

On upgrade, macMender converts existing clipboard entries to an encrypted archive. Older versions cannot read the new format. If you might downgrade, back up your history securely before opening v0.32.0.

## Shortcuts

| Action | Default |
| :-- | :-- |
| Next or previous window | **⌥ Tab** / **⌥ ⇧ Tab** |
| Launcher | **⌃ ⇧ Space**, then **⌘ 1–9** to open a result |
| Clipboard history | **⌃ ⇧ V** |
| Quick Capture (enable in Quick Capture settings) | **⌃ ⌘ S** |
| Snap left, right, or full | **⌃ ⌥ ←** / **→** / **↑** |
| Put the window back | **⌃ ⌥ ↓** |
| Middle click | Three-finger tap |

Quick Capture freezes your displays. Drag to snip, press Space to switch to a window, or choose Screen or All Screens. All Screens combines displays into one PNG in desktop layout. Window and Screen highlight the target under your pointer. All Screens highlights every display. Click or press Return to review the highlighted capture. Tab moves the toolbar and Escape cancels. Every mode opens the same centred, movable editor on the selected display. Hover over a tool for its action and shortcut. Nothing is copied or saved until you choose **Copy** (⌘C), **Save** (⌘S), or **Copy & Save** (⌥⌘S). Press Return for the highlighted action. Reselect lets you try again on the frozen desktop.

Use the markup toolbar to draw freehand (D), add text (T, then click and type), arrows, boxes, highlights, numbered steps, blur or solid covers, or crop the image. Choose a colour for each tool, adjust line thickness for arrows, boxes and freehand drawing, or change the text size. Each tool remembers its settings for future marks. Return places a label and Escape cancels it. Use Cover for private details. Undo with ⌘Z and redo with ⇧⌘Z. The default folder is Desktop. Quick Capture works independently of history. If the shortcut is already assigned, change it in macMender or in System Settings → Keyboard → Keyboard Shortcuts → Screenshots.

The launcher, clipboard, and snapping shortcuts can be recorded again in Settings, and the switcher offers a choice of four.

<details>
<summary><strong>Keys inside previews and the switcher</strong></summary>

| Where | Keys |
| :-- | :-- |
| Window switcher | Arrow keys move, **W** closes, **M** minimizes, release **⌥** to switch, **Esc** cancels |
| Dock preview | Arrow keys select, **Return** opens, **⌘ W** or a middle-click closes, **Esc** dismisses |
| Snap Assist | Arrow keys select, **Return** places the window, any other key dismisses |

</details>

## Privacy

macMender has no account or analytics. Clipboard search and screenshot editing run locally. If you configure the optional network response test, the host you choose receives requests while network details are open.

| Permission | What it is for |
| :-- | :-- |
| **Accessibility**<br>(**System & App Protection Override** from macOS 27.3) | Switching and snapping windows, adjusting scrolling, and pasting from clipboard history |
| **Screen Recording** (optional) | Quick Capture and live window thumbnails. Without access, previews and the switcher show app icons. |
| **System Audio Recording** (optional) | Setting a volume for each app. macOS has no smaller permission for this; nothing is recorded. |
| **Location** (optional) | Showing the name of your Wi-Fi network, which macOS treats as location. Your location is never read. |
| **Bluetooth** (optional) | Turning Bluetooth on and off and connecting your devices. |
| **Downloads folder** (optional) | Scanning downloaded installers in Cleaning. |
| **Notifications** (optional) | System Stats alerts for thresholds you choose. |

Clipboard history is off until you turn it on. History is encrypted locally with a key kept in Keychain. Image text recognition runs on this Mac. Copies marked private are skipped. App exclusions use the frontmost app at polling time and can miss rapid app switches. Unmarked secrets can enter history. By default, up to 100 recent items share 64 MB, plus pins. You can change the count and set automatic expiry. Individual attachments are limited to 16 MB and text to 512 KB. Copied files are references to the originals. Clearing history leaves the system clipboard and saved screenshots alone.

## Resource use

For lower power use, choose a longer refresh interval in **System Stats**. To stop sampling, turn off menu bar readings and alerts and close the stats views. Pausing macMender also stops monitoring.

## Questions

<details>
<summary><strong>Why does macOS ask about screen access again?</strong></summary>
<br>
macOS asks from time to time whether an app may keep reading the screen directly. macMender needs this for window pictures. Choose <strong>Allow</strong> to keep them; everything else works either way.
</details>

<details>
<summary><strong>A shortcut does nothing, or two apps react to it</strong></summary>
<br>
Another app is probably using the same keys. Record a different shortcut under Launcher & Snapping, Clipboard History or Quick Capture. Snapping shortcuts turn off while VoiceOver is on, because VoiceOver uses the same keys.
</details>

<details>
<summary><strong>Previews show icons instead of windows</strong></summary>
<br>
Allow Screen Recording under Privacy in macMender, then quit and reopen it.
</details>

<details>
<summary><strong>Scrolling feels wrong in one app</strong></summary>
<br>
Add the app under Mouse & Trackpad → App Exceptions and let it scroll the way macOS does.
</details>

<details>
<summary><strong>Can it change the spacing of menu bar icons?</strong></summary>
<br>
It can give you Wi-Fi, sound, and battery icons of its own with the spacing you choose, and adjust some other apps one at a time. We found no setting that moves Apple's own icons on macOS 27. See the <a href="docs/UPGRADE.md#menu-bar-spacing-current-evidence">test results</a>.
</details>

<details>
<summary><strong>An app is missing from the volume list</strong></summary>
<br>
Apps appear while they play sound. App volumes need System Audio Recording access, which the Sound control asks for the first time. An app at 100% is left completely alone.
</details>

<details>
<summary><strong>Can I see the welcome tour again?</strong></summary>
<br>
Yes: General → Welcome tour → Show Again. It keeps your settings.
</details>

<details>
<summary><strong>How do I back up my settings?</strong></summary>
<br>
Use Advanced → Backup to export or import them. Launcher, snapping, and clipboard settings are not included yet.
</details>

<details>
<summary><strong>How do I pause or remove it?</strong></summary>
<br>
With macMender in front, press <strong>⌘ ⇧ S</strong> to pause or resume. While paused, you can also click the M in the menu bar and choose <strong>Resume</strong>. To remove it, quit macMender and move it to the Trash. Its settings are in <code>~/Library/Application Support/macMender/</code>.
</details>

Something else? [Open an issue](https://github.com/0hmslice/macMender/issues) with your macOS version, macMender version, and the steps that cause it.

## Build from source

You need Xcode 26 or newer.

```sh
git clone https://github.com/0hmslice/macMender.git
cd macMender
swift test
./script/build_and_run.sh
```

| Option | Result |
| :-- | :-- |
| `BUILD_CONFIGURATION=release` | An optimized build |
| `BUILD_VARIANT=dev` | **macMender Dev**, with its own settings and permissions, so it can run beside the released app |
| `--build-only` | Builds without opening the app |

Builds go to `dist/build.noindex/`. macMender uses some private macOS interfaces for previews, trackpad taps, the control panel, and its Liquid Glass, so a macOS update can affect them. The [engineering notes](docs/UPGRADE.md) cover the design, research, and testing.

---

<p align="center">
  <a href="LICENSE">MIT license</a> · <a href="THIRD_PARTY_NOTICES.md">Third-party notices</a> · <a href="https://github.com/0hmslice/macMender/releases">All releases</a>
</p>
