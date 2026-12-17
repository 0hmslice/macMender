import Foundation

enum SettingsSection: String, CaseIterable, Hashable, Identifiable {
    case overview
    case launcher
    case clipboard
    case quickCapture
    case dockPreviews
    case windowSwitcher
    case dockSettings
    case input
    case keepAwake
    case menuBarSpacing
    case statistics
    case cleaner
    case general
    case profiles
    case privacy
    case advanced

    /// How the sidebar groups its sections.
    enum Group: String, CaseIterable, Identifiable {
        case start
        case features
        case app

        var id: String { rawValue }

        var title: String? {
            switch self {
            case .start: nil
            case .features: "Features"
            case .app: "macMender"
            }
        }
    }

    var id: String { rawValue }

    var group: Group {
        switch self {
        case .overview: .start
        case .launcher, .clipboard, .quickCapture, .dockPreviews, .windowSwitcher, .dockSettings, .input, .keepAwake, .menuBarSpacing, .statistics, .cleaner: .features
        case .general, .profiles, .privacy, .advanced: .app
        }
    }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .launcher: "Launcher & Snapping"
        case .clipboard: "Clipboard History"
        case .quickCapture: "Quick Capture"
        case .dockPreviews: "Dock Previews"
        case .windowSwitcher: "Window Switcher"
        case .dockSettings: "Dock"
        case .input: "Mouse & Trackpad"
        case .keepAwake: "Keep Awake"
        case .statistics: "System Stats"
        case .cleaner: "Cleaning"
        case .menuBarSpacing: "Menu Bar"
        case .general: "General"
        case .profiles: "Profiles"
        case .privacy: "Privacy"
        case .advanced: "Advanced"
        }
    }

    /// One sentence shown under the page title.
    var subtitle: String {
        switch self {
        case .overview: "What macMender is doing right now, and the quickest way to change it."
        case .launcher: "Open apps, do quick sums, and arrange windows from the keyboard, wherever you are."
        case .clipboard: "Find and reuse copied text, images and files."
        case .quickCapture: "Snip a selection, window or screen. Mark it up before you copy or save."
        case .dockPreviews: "Rest the pointer on a Dock icon to see that app's windows, then switch, close, or arrange them."
        case .windowSwitcher: "Switch between individual windows from the keyboard, not just between apps."
        case .dockSettings: "Set the Dock's size, position, and hiding, then apply the changes when you are ready."
        case .input: "Smooth the mouse wheel, choose scroll direction for each device, and add a middle click."
        case .keepAwake: "Keep downloads, presentations, and long tasks running while you step away."
        case .statistics: "Choose live readings for the menu bar and explore activity on this Mac."
        case .cleaner: "Review what Mole finds and move selected items to the Trash."
        case .menuBarSpacing: "Fit more in the menu bar with compact status icons and spacing you choose."
        case .general: "How macMender starts, where it shows up, and how it looks."
        case .profiles: "Save different setups and switch between them."
        case .privacy: "The macOS permissions macMender uses, and what each one is for."
        case .advanced: "Pause everything, back up your settings, and look under the hood."
        }
    }

    var symbolName: String {
        switch self {
        case .overview: "rectangle.grid.2x2"
        case .launcher: "magnifyingglass"
        case .clipboard: "doc.on.clipboard"
        case .quickCapture: "viewfinder"
        case .dockPreviews: "dock.arrow.up.rectangle"
        case .windowSwitcher: "rectangle.on.rectangle"
        case .dockSettings: "dock.rectangle"
        case .input: "computermouse"
        case .keepAwake: "cup.and.saucer"
        case .statistics: "chart.xyaxis.line"
        case .cleaner: "sparkles"
        case .menuBarSpacing: "menubar.rectangle"
        case .general: "gearshape"
        case .profiles: "square.stack.3d.up"
        case .privacy: "hand.raised"
        case .advanced: "wrench.and.screwdriver"
        }
    }

    var searchTerms: String {
        switch self {
        case .overview: "status dashboard running helpers"
        case .launcher: "launcher spotlight search apps window snap assist half quarter maximize center hotkey shortcut"
        case .clipboard: "clipboard history paste win+v copy pin recent text links images files OCR"
        case .quickCapture: "snip snipping tool screenshot screen shot quick capture clipping markup blur draw screenshot shortcut PNG"
        case .dockPreviews: "dock preview hover thumbnail peek close minimize exclude animation live header"
        case .windowSwitcher: "window switcher option alt tab shortcut thumbnail grid strip spaces"
        case .dockSettings: "dock size magnification position auto-hide autohide recent apps indicators"
        case .input: "input scrolling smooth reverse direction speed gain middle click three finger tap app override native bypass"
        case .keepAwake: "sleep awake caffeine presentation timer display power download"
        case .statistics: "stats system monitor temperature sensors cpu gpu ram memory power disk network processes widget graph gauge ring menu bar style appearance"
        case .cleaner: "mole cleanup storage caches temporary logs trash disk"
        case .menuBarSpacing: "menu bar icons spacing compact padding width status wifi wi-fi sound volume battery percentage per app"
        case .general: "startup launch login hide show dock icon appearance liquid glass tint clear transparency about version"
        case .profiles: "profile setup preset create delete custom"
        case .privacy: "privacy permissions accessibility screen recording input monitoring access"
        case .advanced: "safe mode pause diagnostics import export backup configuration save reset"
        }
    }

    static func matching(_ query: String) -> [SettingsSection] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return allCases.filter { section in
            let text = "\(section.title) \(section.subtitle) \(section.searchTerms)"
            return terms.allSatisfy { text.localizedStandardContains($0) }
        }
    }
}
