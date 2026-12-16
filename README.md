<p align="center">
  <img src="Sources/macMender/Resources/Brand/MacMenderAppIcon.png" width="120" alt="macMender icon">
</p>
<h1 align="center">macMender</h1>
<p align="center">
  <strong>The window tools your Mac should have come with.</strong><br>
  Live Dock previews, a real window switcher, a volume slider for every app, and more, in one small app.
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
> **New in v0.30.0:** a control panel you arrange yourself, a volume slider for each app, compact menu bar icons, a new welcome tour, and a new icon. [See what changed](https://github.com/0hmslice/macMender/releases/tag/v0.30.0)

## Features

### See every window from the Dock

Rest the pointer on a Dock icon to see all of that app's windows, live, including minimized ones and those on other Spaces.

- **Act without switching.** Close, minimize, or go full screen from the preview. Hide or quit the app from its header.
- **Peek first.** Rest on a preview to see that window at full size, in place.
- **Arrange.** Right-click a preview to send the window to half the screen, the center, or the next display.
- **Drop into the right window.** Drag a file onto a Dock icon, then rest on a preview to bring that window forward.

### A control panel that is yours

<table>
  <tr>
    <td width="50%" valign="top"><img src=".github/assets/v0.30.0/control-panel.png" alt="The control panel: Wi-Fi, Bluetooth, battery, Keep Awake, display, and sound controls in clear Liquid Glass, with round buttons for Dark Mode, Night Shift, microphone, and screenshots"></td>
    <td width="50%" valign="top"><img src=".github/assets/v0.30.0/app-volumes.png" alt="The Sound control open, with the Mac's volume at the top and separate sliders for two apps"><br><br><strong>A volume for every app</strong><br>Turn the music down without touching the call. Your Mac's volume stays on top, and each app that is playing gets a slider of its own.<br><br><strong>Arranged your way</strong><br>Add, remove, resize, and drag the controls. Put the launcher, clipboard, or lock screen next to Wi-Fi and Bluetooth.</td>
  </tr>
</table>

macMender can show Wi-Fi, sound, and battery as one compact group, with the spacing you choose. Click it for the panel, or scroll over the speaker to change the volume. Turn it on in **Settings → Menu Bar**, which also helps you hide Apple's own icons to get the space back.

### Switch windows, not just apps

<p align="center">
  <img src=".github/assets/v0.30.0/switcher.png" width="720" alt="The window switcher: four windows as cards on a glass panel, the selected one outlined, with close and minimize buttons">
</p>

Hold **⌥** and press **Tab** to see every open window, then release to switch. Press **W** to close the selected window or **M** to minimize it without leaving the switcher.

### Open anything, paste anything

<table>
  <tr>
    <td width="58%" valign="top"><img src=".github/assets/v0.30.0/launcher.png" alt="The launcher showing window commands that match the word half"></td>
    <td width="42%" valign="top"><img src=".github/assets/v0.30.0/clipboard.png" alt="The clipboard panel with recent and pinned entries"></td>
  </tr>
  <tr>
    <td valign="top"><strong>Launcher</strong> · ⌃ ⇧ Space<br>Type part of an app's name or its initials. Sums, web addresses, and window commands work too. Prefer ⌘ Space? Settings show you how to swap it with Spotlight.</td>
    <td valign="top"><strong>Clipboard history</strong> · ⌃ ⇧ V<br>Search and paste the last 40 things you copied, and pin the ones you reuse. Off until you turn it on.</td>
  </tr>
</table>

### Snap windows into place

| Press | The window in front |
| :-- | :-- |
| **⌃ ⌥ ←** or **⌃ ⌥ →** | Fills the left or right half. Snap Assist then offers your other windows for the other side. |
| **⌃ ⌥ ↑** | Fills the screen |
| **⌃ ⌥ ↓** | Goes back to where it was |

The launcher adds quarters, top and bottom halves, and center.

### Everything else, one click away

<table>
  <tr>
    <td width="44%" valign="top"><img src=".github/assets/v0.30.0/quick-controls.png" alt="The macMender menu: Launcher and Clipboard, four feature switches, buttons that arrange a window, and Keep Awake"></td>
    <td width="56%" valign="top"><img src=".github/assets/v0.30.0/overview.jpg" alt="The Overview page: each feature with its status and a switch"></td>
  </tr>
  <tr>
    <td valign="top"><strong>The macMender menu</strong><br>Open the launcher or clipboard, switch features on and off, arrange the window in front, or keep your Mac awake.</td>
    <td valign="top"><strong>Settings that make sense</strong><br>One page for each feature, built with Apple's Liquid Glass.</td>
  </tr>
</table>

### Choose your glass

<p align="center">
  <img src=".github/assets/v0.30.0/liquid-glass.jpg" alt="The control panel over the same colourful background three times, with clear, half tinted, and fully tinted Liquid Glass">
</p>
<p align="center"><em>Clear, half tinted, and fully tinted</em></p>

This is Apple's own Liquid Glass, with a slider just for macMender. Let more of your desktop through or make the panels easier to read, and the sidebar, previews, switcher, launcher, clipboard, control panel, and macMender menu all follow. It matches your macOS setting until you move it. Left clear, the control panel looks just like Control Center. The slider needs macOS 27.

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
    <td width="50%"><img src=".github/assets/v0.30.0/onboarding.jpg" alt="The first page of the welcome tour, with the macMender icon surrounded by its features"></td>
    <td width="50%"><img src=".github/assets/v0.30.0/menu-bar.jpg" alt="Menu Bar settings with compact status icons and a spacing slider"></td>
  </tr>
  <tr>
    <td><img src=".github/assets/v0.30.0/dock-previews.jpg" alt="Dock Previews settings with preview size and timing sliders"></td>
    <td><img src=".github/assets/v0.30.0/window-switcher.jpg" alt="Window Switcher settings with shortcut, layout, and thumbnail size"></td>
  </tr>
  <tr>
    <td><img src=".github/assets/v0.30.0/mouse-trackpad.jpg" alt="Mouse and Trackpad settings with smoothing sliders and a response preview"></td>
    <td><img src=".github/assets/v0.30.0/general.jpg" alt="General settings with the Liquid Glass slider and a live sample"></td>
  </tr>
</table>
<p align="center"><img src=".github/assets/v0.30.0/edit-controls.png" width="372" alt="Editing the control panel: each control has buttons to remove or resize it, and more controls can be added below"></p>
</details>

## Install

You need **an Apple silicon Mac with macOS 26 or newer**.

1. Download the ZIP from [the latest release](https://github.com/0hmslice/macMender/releases/latest) and unzip it.
2. Move **macMender.app** to **Applications** and open it.
3. Follow the short welcome tour to pick the features you want, and allow access when asked.

> [!IMPORTANT]
> macMender is signed but **not notarized by Apple**, so macOS may block it the first time. If it does, open **System Settings → Privacy & Security** and choose **Open Anyway**.

To update, quit macMender and replace the app in Applications. Your settings are kept.

## Shortcuts

| Action | Default |
| :-- | :-- |
| Next or previous window | **⌥ Tab** / **⌥ ⇧ Tab** |
| Launcher | **⌃ ⇧ Space**, then **⌘ 1–9** to open a result |
| Clipboard history | **⌃ ⇧ V** |
| Snap left, right, or full | **⌃ ⌥ ←** / **→** / **↑** |
| Put the window back | **⌃ ⌥ ↓** |
| Middle click | Three-finger tap |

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

Everything stays on your Mac. macMender has no account and no analytics.

| Permission | What it is for |
| :-- | :-- |
| **Accessibility**<br>(**System & App Protection Override** from macOS 27.3) | Switching and snapping windows, adjusting scrolling, and pasting from clipboard history |
| **Screen Recording** (optional) | Pictures of your windows in previews and the switcher. Without it you see app icons. |
| **System Audio Recording** (optional) | Setting a volume for each app. macOS has no smaller permission for this; nothing is recorded. |
| **Location** (optional) | Showing the name of your Wi-Fi network, which macOS treats as location. Your location is never read. |
| **Bluetooth** (optional) | Turning Bluetooth on and off and connecting your devices. |

The last three are only asked for once you use the control panel.

Clipboard history is off until you turn it on. It is kept in a file only your Mac account can open and skips copies that password managers mark as private. **The file is not encrypted**, so clear anything sensitive you copy.

## Light on your Mac

macMender waits until you use it. Measured on a MacBook Air with M2:

| Situation | CPU | macOS |
| :-- | --: | :-- |
| In the background, or while the pointer moves | 0% | 27.2 |
| Settings open | under 0.1% | 27.3 |
| Changing one app's volume | about 0.2% | 27.3 |
| A live Dock preview open | about 2% | 27.2 |

The app takes about 6 MB on disk and around 100 MB of memory with Settings open.

## Questions

<details>
<summary><strong>Why does macOS ask about screen access again?</strong></summary>
<br>
macOS asks from time to time whether an app may keep reading the screen directly. macMender needs this for window pictures. Choose <strong>Allow</strong> to keep them; everything else works either way.
</details>

<details>
<summary><strong>A shortcut does nothing, or two apps react to it</strong></summary>
<br>
Another app is probably using the same keys. Record a different shortcut under Launcher & Snapping or Clipboard History. Snapping shortcuts turn off while VoiceOver is on, because VoiceOver uses the same keys.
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
Choose Pause in the macMender menu to stop everything at once. To remove it, quit macMender and move it to the Trash. Its settings are in <code>~/Library/Application Support/macMender/</code>.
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
