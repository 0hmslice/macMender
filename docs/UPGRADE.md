# macMender utility upgrade

Research checked September 23, 2026; Dock preview work added November 19, 2026; settings redesign added November 20, 2026; launcher, snapping, and clipboard history added December 15, 2026. The v0.22.0 public preview builds on v0.11.0 and keeps existing profiles and direction rules. Its download is signed with an Apple Development certificate and is not notarized.

## Settings window

Every settings page is built from one small kit in `Views/DesignSystem/SettingsKit.swift`: `SettingsPage` (a width-limited native grouped form that opens with the section's header), `SettingsToggle`, `SettingsSlider`, `SettingsRow`, and `SettingsStatusBadge`. Pages compose these and draw no cards of their own, so widths, spacing, and control placement match from page to page.

- **Sections.** Dock Previews, Window Switcher, and Dock are separate pages; they used to share one page behind a segmented control, so links to "Dock Previews" opened the switcher. The sidebar groups pages under Features and macMender.
- **Sliders** snap in their binding and are drawn without tick marks. Dependent controls are disabled or hidden when the setting they depend on is off.
- **Liquid Glass.** SwiftPM records the deployment target (macOS 14) as the SDK an app was built with, and macOS reads that as "built for an old system" and draws the previous look. `script/build_and_run.sh` rewrites the recorded SDK to the one really used (`vtool -set-build-version`) before signing, so on macOS 26 and later the sidebar, toolbar, and controls are the system's Liquid Glass. The settings sidebar is the one exception: the system's sidebar glass shows almost nothing of what is behind the window (a neutral dark grey over a pure red test backdrop), so `SidebarView` gives it a behind-window frosted backdrop in the popover material, which measured clearly red on the same test and keeps the text readable.
- **Onboarding** is four steps (Welcome, Choose Your Features, Allow Access, done) built from the same kit. Its switches change real settings; the old six-step flow was mostly informational. The Mendy mascot and its images are gone, which took the app from about 41 MB to about 5 MB.
- **Quick controls.** The menu bar dropdown is a grid of tiles in the style of Control Center, with Keep Awake and Pause, and sizes itself to its content.
- **Window switcher (v0.21.0).** Its cards, glass panel, and window buttons are the ones Dock previews use (`Views/WindowCardParts.swift`), and the panel takes its size from its content. While it is open the arrow keys move the selection, W closes the selected window, and M minimizes it. The modifier's release is now delivered to apps as well as acted on; swallowing it left the modifier "held" as far as other apps could tell. Finding windows still happens on the main thread when the switcher opens, because a quick tap of the shortcut must switch to the next window without waiting.
- **Idle cost.** Pointer movement is only monitored while the pointer is at the Dock: the Dock's own accessibility notification says when an icon is under the pointer, and the monitors are removed when the pointer leaves that edge of the screen. Watching every movement cost about 2.5% of a core whenever the pointer moved; it now costs nothing. If the notification cannot be registered, the app falls back to watching movement.
- **Wording.** "Safe Mode" and "Pause Helpers" were two names for one switch; it is "Pause macMender" everywhere. Input Monitoring is no longer listed under Privacy because no feature uses it.
- **Behaviour fixes found in review:** the quick-control middle-click switch could stick off when another trigger was chosen; changing scroll direction no longer marks the smoothing preset as custom; the Dock's magnified size can no longer be set below its icon size.

## Launcher, snapping, and clipboard (v0.22.0)

- **Shortcuts** are Carbon hot keys (`GlobalHotkeyService`), which need no Input Monitoring permission. Registration does not fail when another utility already uses the same keys, so both can react. Snap shortcuts are withdrawn while VoiceOver is on: ⌃⌥ with the arrow keys is how VoiceOver moves.
- **Launcher.** `LauncherSearchEngine` ranks apps, window commands, sums, and addresses, with no file or network access per keystroke. Apps are scanned in the background and reused for five minutes. Web searches open Google in the default browser, and only when chosen.
- **Snapping** remembers where a window was before it was snapped. Snapping it again keeps that frame; moving it by hand in between replaces it (`SnapFrameMemory`).
- **Clipboard history is off by default** because it keeps what people copy. Entries are in `clipboard-history.json` with owner-only permissions, unencrypted. Items marked with the nspasteboard.org concealed, transient, or auto-generated types are skipped. Apps that do not mark their secrets cannot be recognised.
- These settings are kept in user defaults, not in profiles, so they are not part of exported backups.

### Window capture on macOS 27.3

Tested on 27.3 (26C62): the window-server capture now passes through ScreenCaptureKit and waits on its own asynchronous reply. macMender ran one capture per window in a Swift task group, so with as many windows as the Mac has cores every thread in Swift's shared pool was waiting and none was left to deliver the replies. Each capture gave up after 30 seconds, and 2 of 10 succeeded. Seven at once worked, eight did not, on an 8-core Mac. Captures now run on their own queue (`WindowThumbnailCapturer`): 10 windows take about 0.2 seconds.

### Liquid Glass slider

macOS 27 keeps its Liquid Glass slider in the global default `NSGlassTintAmount`. macMender sets the same default in its own domain, so the system draws the chosen amount for macMender's windows and no other app changes. AppKit reads the value once, so macMender also posts AppKit's internal `NSGlassEffectDiffusionDidChangeNotification` inside its own process; if a later macOS drops it, a change applies at the next launch instead.

On macOS 27.3 in dark mode, amounts from 0 to 0.5 barely change the glass and nearly all the difference is between 0.5 and 1. The slider gives that faint half its first fifth. The settings sidebar is a separate material, so it gets a matching layer of window colour.

### Permission screen on macOS 27.3

Privacy & Security now separates Accessibility apps, such as screen readers, from **System & App Protection Override**, where utilities like this one are listed. Onboarding shows the matching steps for the running version.

## Comparison and decisions

| Utility | Useful reference | macMender decision |
| --- | --- | --- |
| [LinearMouse](https://linearmouse.app/en/) | Profiles vary by device, app, and display; independent mouse and trackpad scrolling. | Keep profile-owned rules; add an explicit native-scroll bypass and preserve rules/direction when changing presets. Physical device identity needs a separate HID implementation. |
| [BetterMouse](https://better-mouse.com/) | Per-app exceptions and configurable scrolling; vendor hardware and button controls. | Add an application picker for apps that are not running. Fix axis control precedence and cancel scroll tails on pause/input changes. Vendor-specific hardware controls are outside this upgrade. |
| [AltTab](https://alt-tab.app/) | Window-based switching, thumbnails, keyboard workflows, and window search. | Add backwards cycling with Shift, paired key handling, and initial selection of the next window when the frontmost window leads the list. Search within the overlay remains a future feature. |
| [Amphetamine](https://apps.apple.com/us/app/amphetamine/id937984704?mt=12) | Timed or indefinite keep-awake sessions. | Add a small local Keep Awake service using IOKit assertions, optional display wakefulness, and menu bar session controls. No triggers, helper installation, or closed-lid override. |
| [Bartender 7](https://www.macbartender.com/) | Searchable menu items, automation, profiles and advertised spacing controls for macOS 27. | Add settings search and clearer quick controls. A menu-item manager is a separate project: this upgrade does not imply that writing legacy preferences reproduces Bartender's implementation. |
| [Ice](https://github.com/jordanbaird/Ice/discussions/588) | Its Tahoe announcement documents changed menu bar behavior and third-party relaunch requirements. | Treat successful preference writes and visible system changes separately. Keep readback verification and rollback. |

These are product comparisons, not copied implementations. No new third-party dependency or background agent was added.

## Menu bar spacing: current evidence

The evidence changed during this investigation. [Menu Bar Spacing's author](https://sindresorhus.com/menu-bar-spacing) reports that the old hidden settings stopped working with the macOS 27 menu bar rewrite. However, [Pelmet 0.3.0-beta.5, published September 23](https://github.com/fif7y/pelmet/releases/tag/v0.3.0-beta.5), explicitly claims changes to the clock and Control Center using those preferences plus a restart of **MenuBarAgent**. [Beta 7](https://github.com/fif7y/pelmet/releases/tag/v0.3.0-beta.7) adds a one-point setting.

Its tagged [IconSpacingApplier](https://github.com/fif7y/pelmet/blob/v0.3.0-beta.7/Pelmet/App/IconSpacingApplier.swift) and [spacing model](https://github.com/fif7y/pelmet/blob/v0.3.0-beta.7/Packages/PelmetCore/Sources/PelmetCore/IconSpacing.swift) identify a reproducible mechanism:

- Set `NSStatusItemSpacing` and `NSStatusItemSelectionPadding` in the **current-user, current-host global** preference domain.
- Use the requested spacing with selection padding bounded between 6 and 16, preserving room to click small icons.
- Restart `com.apple.MenuBarAgent`, the new system icon host, rather than Control Center. Relaunch other apps separately if needed.

This is primary-source evidence of a new working claim, not independent proof that **all** icons respond. A setting value is not an exact visible edge-to-edge gap: individual glyph widths, hit regions, protected indicators, and other hosts can differ. The Apple menu at the far left and application menu titles are also distinct from right-hand status items. [Apple's native menu bar guide](https://support.apple.com/guide/mac-help/customize-the-menu-bar-mchl4af84660/27/mac/27) does not document a public global gap control.

macMender's implementation:

- macOS 26 and older: preserve preference writes with Control Center refresh; disclose the possible screen-sharing interruption.
- macOS 27: report **unverified** system-wide support and do not restart MenuBarAgent during Apply. The newly reported path was tested locally before this decision; it did not move Apple’s items. macMender’s own item width can still update immediately.
- Future major versions: leave system refresh unconfirmed instead of assuming compatibility.
- Read back both keys after applying; restore the original values if either write fails. Reset deletes both overrides and restores macOS's choice of macMender icon width.
- The preview remains illustrative, not a pixel-accurate promise.

### Local verification: September 23, 2026

With the owner's approval, we measured Accessibility item frames on **macOS 27.0, build 26A428**, applied wide and tight settings through the upgraded macMender UI, verified both preference values, and confirmed that MenuBarAgent acquired a new process ID after each restart. A second tight-setting sample after the layout settled produced the same frames.

| Adjacent Apple items | Before | Wide (24 / 16) | Tight (1 / 6) | Restored |
| --- | ---: | ---: | ---: | ---: |
| Wi-Fi → Sound | 16 pt | 16 pt | 16 pt | 16 pt |
| Sound → Battery | 16 pt | 16 pt | 16 pt | 16 pt |
| Battery → Control Center | 16 pt | 16 pt | 16 pt | 16 pt |
| Control Center → Clock | 13.5 pt | 13.5 pt | 13.5 pt | 13.5 pt |

These are gaps between Accessibility frames (`next.x − previous.maxX`), not measurements of individual glyph pixels. All five items' settled frames were unchanged. The original global preferences were **0 / 0**; those exact values and the original macMender selection were restored, and all five frames matched the baseline again. Raw non-personal measurements are in [menu-bar-spacing-measurements.json](menu-bar-spacing-measurements.json).

**Result:** the reported MenuBarAgent method did not produce system-wide spacing changes on this Mac. This directly rules out claiming success for *all icons* in this test. It does not prove that another technique, OS build, or future release cannot work. Protected recording indicators, input-source items, other displays, and the left-hand Apple/application menus were not independently tested. We did not log out, change security settings, inject code, or restart third-party apps.

### Local verification: November 20, 2026

Repeated on **macOS 27.2.1, build 26B131**. Wide (24 / 16) and tight (1 / 6) values were written to the current-host global domain, `MenuBarAgent` was restarted each time (a new process ID confirmed it), and frames were read after the layout settled. All four gaps between Apple's five items stayed at 16 pt in every phase. The original 0 / 0 values were restored. A search of other tools' notes the same day found no reported fix; one states that Apple's own items keep their spacing whatever the value.

**Result:** no change since September. Apple's own menu bar items still ignore these preferences.

### Why, and what macMender does instead: December 15, 2026

On **macOS 27.3, build 26C62**, `MenuBarAgent` works out each gap as `max(0, spacing − left inset − right inset)`. `spacing` is compiled in as 16 points and is only lowered, to no less than 14, when the menu bar is crowded. Apple's items have no inset and other apps' items have 8 on each side, so Apple's gaps are 16 points and nothing feeds a preference into them. The spacing preferences are read by AppKit inside each *other* app when it launches.

So macMender offers two things that do work:

- **Compact status icons.** macMender draws its own Wi-Fi, sound, and battery icons as one item, with the gap you choose. People hide Apple's in System Settings; no app can do that for them.
- **Spacing for one app.** The same preferences written to one app's own domain affect that app alone, after it reopens. Sandboxed apps keep theirs in a protected container, so they are listed but not changed.

## Control panel

Clicking the compact icons opens a panel in the style of Control Center. macOS 27 reports every click on a menu bar item at the item's centre and does not deliver scrolling to it, so the panel is shared by all three icons, and scrolling over the speaker is watched from outside.

- **Control Center's own glass.** SwiftUI's regular glass is greyer than Control Center's. `SystemPanelGlass` asks `NSGlassEffectView` for the system's panel variant, and `ControlPanelShade` adds the soft blur and 10% dimming macOS puts behind it. Both were matched by photographing the two panels over the same white, grey, and coloured windows. This glass ignores the Liquid Glass amount set in macOS, so macMender's own slider adds a black tint to it instead. If either private piece disappears, the panel falls back to regular glass or to dimming alone.
- **No cost when closed.** Statuses come from system notifications. Brightness, appearance, Night Shift, and Bluetooth are read only while the panel is open.
- **Private functions fail quietly.** Brightness, Dark Mode, Night Shift, and Bluetooth power have no public API. Each function is looked up at run time through `PrivateSymbol`, and a missing one removes its control.
- **Volume for each app.** `AppVolumeTap` uses Core Audio process taps (macOS 14.2): the app's sound is taken before it reaches the output and played back, scaled, through a private device. An app at full volume is not touched, and playback runs only while the app makes sound. A headset's microphone is switched off in that device. macOS requires System Audio Recording access, which macMender asks for from the Sound card; nothing is recorded.
- **Left out.** Joining Wi-Fi networks, Focus, AirDrop, Now Playing, and switching Low Power Mode either have no dependable way in for other apps or need an administrator. The panel links to System Settings for the first.

## App icon

`Design/AppIcon.icon` is a layered Icon Composer file: a thread that forms an M and ends in the eye of a needle. The build compiles it with `actool`, so macOS 26 and later draw its glass, dark, clear, and tinted versions, and earlier versions use a flat copy. Shapes must be outlines, because `actool` fills strokes in that copy. `MacMenderStatusIcon` redraws the same mark on the menu bar's pixel grid, and `MacMenderAppIcon.png` is the copy shown inside the app and in the README.

## Dock previews rebuild

Dock previews were rebuilt as their own feature instead of a mode of the window switcher.

- **Every window.** Discovery now includes minimized windows, windows of hidden apps, full-screen windows, and windows on other Spaces. Accessibility only lists windows on visible Spaces, so other-Space windows are found by probing remote Accessibility tokens and are confirmed against the window server before they are shown.
- **Interaction.** Each preview has close, minimize/restore, and full-screen buttons on hover. Middle-click closes. The context menu adds Close All, Hide, and Quit. Closing or minimizing updates the preview in place.
- **Peek.** Resting the pointer on a card for half a second shows that window at full size: in place when it is on screen, centered when it is minimized, hidden, or on another Space. The peek ignores the pointer and sits just beneath the preview.
- **Keyboard.** While the pointer is over a preview, arrow keys move between cards, Return brings the selected window forward, Command-W closes it, and Escape dismisses. A key-down event tap exists only while a preview is open, and it passes every key through unless the pointer is over the preview, so typing with the pointer parked on the Dock is unaffected.
- **Minimized windows in the Dock** show a preview of that window. The Dock tile carries only the window's title, so the owning application is found by matching minimized windows by title.
- **Header.** Each preview names its application and window count, with Hide and Quit buttons.
- **Arranging.** The right-click menu moves a window to the left or right half, fills or centers it on its screen, or sends it to the next display. The menu is an AppKit menu; a SwiftUI context menu on the constantly redrawing preview opened but did not run its actions.
- **Drag and drop.** A drag that starts away from the Dock and carries items shows previews as it crosses Dock icons; resting on a card for half a second brings that window forward so the item can be dropped into it.
- **Exclusions.** Applications can be listed to never show a preview.
- **Near-live thumbnails.** The highlighted card and an open peek refresh about ten times a second and the other cards about three, one awaited batch at a time.
- **Window switcher.** Opens with the current Space at once, then appends windows from other Spaces found off the main thread.
- **One window comes forward.** Clicking a preview raises that window only, switching Space when needed, instead of bringing every window of the app to the front.
- **Hover detection.** An Accessibility observer on the Dock reports the hovered icon. Pointer movement is only examined within the Dock's screen-edge band, so movement elsewhere costs a rectangle test rather than a round trip to the Dock.
- **Pointer behavior.** Sliding along the Dock swaps previews almost immediately. A corridor from the icon to the preview keeps it open while the pointer travels to a distant card, even across neighboring icons.
- **Thumbnails** are captured from the window server off the main thread, in parallel, and refresh while the preview is open.
- **Placement** follows the Dock: above a bottom Dock, beside a left or right Dock, on whichever display the Dock is on. Cards keep each window's proportions, wrap into balanced rows, shrink before any window is hidden, and report an overflow count beyond that.
- **Settings.** Schema 7 replaces the layout, thumbnail-width, and linger settings with preview size, a stay-open delay, and toggles for titles, window buttons, live previews, and which windows to include. Earlier settings decode unchanged; hover delay and animation duration move to the new defaults only if they were never customized.

Private interfaces used: `CGSHWCaptureWindowList` (capture), `_SLPSSetFrontProcessWithOptions` and `SLPSPostEventRecordTo` (single-window focus), `CGSCopySpacesForWindows` and `CGSCopyManagedDisplaySpaces` (Spaces), `_AXUIElementCreateWithRemoteToken` and `_AXUIElementGetWindow` (window identity). All are resolved at run time; if one disappears the feature degrades to public API (ScreenCaptureKit capture, whole-app activation, current-Space windows) rather than failing to launch. The implementation is independent of the GPL-licensed utilities that use the same interfaces.

Verified on macOS 27.2 (26B131) with a bottom, auto-hiding, magnified Dock on one display: hover, hand-off between icons, travel to the preview, close button, middle-click close, minimize and restore, single-window raise (confirmed by window-server order), activation of a full-screen window on another Space, peek, arrow-key selection with Return, Command-W and Escape, a minimized-window tile preview restoring its window, previews for a hidden app, the right-click menu and window arranging, header Hide and Quit, drag-and-drop spring-loading, and placement beside a left Dock. Not yet exercised on real hardware: a right-side Dock and multiple displays (covered by unit-tested geometry only), and other-Space windows appearing in the keyboard switcher.

## Architecture and behavior

- `ScrollEventPoster` owns one timer and a bounded momentum accumulator instead of scheduling 4–18 independent closures for every wheel event. The timer exists only while scrolling. Cancellation waits for the posting queue, so completed pauses cannot leave queued scroll events behind.
- `ScrollTransformer` resolves per-axis smoothing and gain. Explicit app overrides win; otherwise axis and device switches both need to permit smoothing. Trackpad/continuous input retains native momentum.
- `SwitcherKeyboardRouter` is independent of event-tap installation and can be tested without global keyboard access. Shift reverses direction; extra Command/Control modifiers do not accidentally trigger Option-Tab.
- `KeepAwakeService` owns assertion acquisition, replacement, expiration, and release. The injectable system boundary lets tests verify failures without changing the test machine's sleep state. Sessions do not persist or auto-start.
- `ProfileStore` respects task cancellation, reports save errors, flushes on normal application termination, writes imports before adopting them in memory, and backs up the current in-memory settings including pending edits.
- App lookup in the scroll path has a bounded, one-second cache. Thumbnail results publish once per batch instead of once per image. Sleep cancels active helpers; wake refreshes their state.
- Settings search matches section titles, descriptions, and useful synonyms. Existing view components and native sidebar controls are reused.

## Remaining work worth a separate change

1. Physical mouse/trackpad matching through HID: current classification distinguishes continuous input from discrete wheels, not individual hardware. The UI now says so and hides the ineffective separate Magic Mouse rule.
2. Window search and configurable per-application window exclusions. The current catalog and overlay can support this, but keyboard text routing needs its own interaction design.
3. The keyboard window switcher still discovers current-Space windows on the main thread and has its own card design; move it fully onto the shared engine and visual style. Thumbnails are frequent snapshots, not a video stream.
4. Menu item organization using an independently validated macOS 27 implementation. Avoid unsupported Control Center preference guesses or process injection.
5. Developer ID signing, notarization, and a physical-device test matrix before moving beyond the public preview.

## Validation

Automated tests cover scroll distance conservation, rapid bursts, reversal, cancellation, axis precedence, native bypass, preset preservation, old configuration decoding, numeric limits, unsupported schemas, debounced saves, backups, import failure, keyboard routing, settings search, power assertion lifecycle, menu bar rollback/version policy, and Dock preview layout, placement, pointer safe zone, and settings migration. Tests use temporary settings directories and mocked power/preference operations; they do not change global preferences or grant permissions.

The [GitHub Actions workflow](../.github/workflows/ci.yml) builds, tests, and compiles release mode with Xcode 26.3 on macOS 15. It runs for pull requests and pushes to `main`, with a manual trigger available. Local build, test, UI inspection and optimized-build results are recorded in the upgrade PR. Hardware-specific scrolling feel and Apple system icon spacing are not inferred from unit tests.
