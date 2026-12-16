import AppKit
import Carbon
import CoreGraphics
import Foundation

/// A user-customizable global Carbon hotkey (virtual keyCode + Carbon modifier bitmask).
struct CustomHotkey: Codable, Equatable, Hashable, Sendable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let defaultLauncher = CustomHotkey(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(controlKey | shiftKey))
    static let defaultClipboard = CustomHotkey(keyCode: UInt32(kVK_ANSI_V), carbonModifiers: UInt32(controlKey | shiftKey))
    static let defaultSnapLeft = CustomHotkey(keyCode: UInt32(kVK_LeftArrow), carbonModifiers: UInt32(controlKey | optionKey))
    static let defaultSnapRight = CustomHotkey(keyCode: UInt32(kVK_RightArrow), carbonModifiers: UInt32(controlKey | optionKey))
    static let defaultSnapMaximize = CustomHotkey(keyCode: UInt32(kVK_UpArrow), carbonModifiers: UInt32(controlKey | optionKey))
    static let defaultSnapRestore = CustomHotkey(keyCode: UInt32(kVK_DownArrow), carbonModifiers: UInt32(controlKey | optionKey))

    var displaySymbol: String {
        var parts = ""
        if carbonModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        let keyLabel = Self.keyName(for: keyCode)
        return parts.isEmpty ? keyLabel : "\(parts) \(keyLabel)"
    }

    /// Whether macOS itself uses this shortcut, as Spotlight does with ⌘ Space. Registering a
    /// shortcut succeeds even then, so it has to be checked separately.
    var isUsedByMacOS: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let shortcuts = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return shortcuts.contains { shortcut in
            shortcut[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && (shortcut[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == keyCode
                && (shortcut[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == carbonModifiers
        }
    }

    static func from(event: NSEvent) -> CustomHotkey? {
        from(keyCode: UInt32(event.keyCode), modifierFlags: event.modifierFlags)
    }

    /// Pure, testable constructor for hotkey validation.
    static func from(keyCode: UInt32, modifierFlags: NSEvent.ModifierFlags) -> CustomHotkey? {
        let flags = modifierFlags.intersection([.control, .option, .shift, .command])
        // Require at least one primary modifier (Control, Option, or Command) so plain typing isn't hijacked.
        guard !flags.intersection([.control, .option, .command]).isEmpty else {
            return nil
        }
        let modifierOnlyCodes: Set<UInt32> = [
            UInt32(kVK_Command), UInt32(kVK_RightCommand),
            UInt32(kVK_Shift), UInt32(kVK_RightShift),
            UInt32(kVK_Option), UInt32(kVK_RightOption),
            UInt32(kVK_Control), UInt32(kVK_RightControl),
            UInt32(kVK_CapsLock), UInt32(kVK_Function)
        ]
        guard !modifierOnlyCodes.contains(keyCode) else { return nil }

        var carbonMods: UInt32 = 0
        if flags.contains(.control) { carbonMods |= UInt32(controlKey) }
        if flags.contains(.option) { carbonMods |= UInt32(optionKey) }
        if flags.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        if flags.contains(.command) { carbonMods |= UInt32(cmdKey) }
        return CustomHotkey(keyCode: keyCode, carbonModifiers: carbonMods)
    }

    private static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: "Space"
        case kVK_Return: "↵"
        case kVK_Tab: "⇥"
        case kVK_Delete: "⌫"
        case kVK_ForwardDelete: "⌦"
        case kVK_Escape: "Esc"
        case kVK_LeftArrow: "←"
        case kVK_RightArrow: "→"
        case kVK_UpArrow: "↑"
        case kVK_DownArrow: "↓"
        case kVK_ANSI_A: "A"
        case kVK_ANSI_B: "B"
        case kVK_ANSI_C: "C"
        case kVK_ANSI_D: "D"
        case kVK_ANSI_E: "E"
        case kVK_ANSI_F: "F"
        case kVK_ANSI_G: "G"
        case kVK_ANSI_H: "H"
        case kVK_ANSI_I: "I"
        case kVK_ANSI_J: "J"
        case kVK_ANSI_K: "K"
        case kVK_ANSI_L: "L"
        case kVK_ANSI_M: "M"
        case kVK_ANSI_N: "N"
        case kVK_ANSI_O: "O"
        case kVK_ANSI_P: "P"
        case kVK_ANSI_Q: "Q"
        case kVK_ANSI_R: "R"
        case kVK_ANSI_S: "S"
        case kVK_ANSI_T: "T"
        case kVK_ANSI_U: "U"
        case kVK_ANSI_V: "V"
        case kVK_ANSI_W: "W"
        case kVK_ANSI_X: "X"
        case kVK_ANSI_Y: "Y"
        case kVK_ANSI_Z: "Z"
        case kVK_ANSI_0: "0"
        case kVK_ANSI_1: "1"
        case kVK_ANSI_2: "2"
        case kVK_ANSI_3: "3"
        case kVK_ANSI_4: "4"
        case kVK_ANSI_5: "5"
        case kVK_ANSI_6: "6"
        case kVK_ANSI_7: "7"
        case kVK_ANSI_8: "8"
        case kVK_ANSI_9: "9"
        case kVK_ANSI_Minus: "-"
        case kVK_ANSI_Equal: "="
        case kVK_ANSI_LeftBracket: "["
        case kVK_ANSI_RightBracket: "]"
        case kVK_ANSI_Backslash: "\\"
        case kVK_ANSI_Semicolon: ";"
        case kVK_ANSI_Quote: "'"
        case kVK_ANSI_Comma: ","
        case kVK_ANSI_Period: "."
        case kVK_ANSI_Slash: "/"
        case kVK_ANSI_Grave: "`"
        case kVK_F1: "F1"
        case kVK_F2: "F2"
        case kVK_F3: "F3"
        case kVK_F4: "F4"
        case kVK_F5: "F5"
        case kVK_F6: "F6"
        case kVK_F7: "F7"
        case kVK_F8: "F8"
        case kVK_F9: "F9"
        case kVK_F10: "F10"
        case kVK_F11: "F11"
        case kVK_F12: "F12"
        default: "Key \(keyCode)"
        }
    }
}

enum LauncherQuickAction: String, CaseIterable, Identifiable, Sendable {
    case clipboardHistory
    case macMenderSettings
    case lockScreen
    case sleepMac

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clipboardHistory: "Clipboard History"
        case .macMenderSettings: "macMender Settings"
        case .lockScreen: "Lock Screen"
        case .sleepMac: "Sleep Mac"
        }
    }

    var defaultSubtitle: String {
        switch self {
        case .clipboardHistory: "Browse and paste your recent copies"
        case .macMenderSettings: "Configure shortcuts, snapping, and tools"
        case .lockScreen: "Lock your Mac immediately"
        case .sleepMac: "Put your Mac to sleep"
        }
    }

    var symbolName: String {
        switch self {
        case .clipboardHistory: "doc.on.clipboard.fill"
        case .macMenderSettings: "slider.horizontal.3"
        case .lockScreen: "lock.fill"
        case .sleepMac: "moon.fill"
        }
    }

    var keywords: [String] {
        switch self {
        case .clipboardHistory: ["clipboard", "clip", "paste", "history", "copy", "copied", "cb"]
        case .macMenderSettings: ["macmender", "settings", "preferences", "config", "shortcuts"]
        case .lockScreen: ["lock", "screen", "security", "sleep"]
        case .sleepMac: ["sleep", "suspend", "nap"]
        }
    }
}

enum WindowSnapAction: String, CaseIterable, Identifiable, Sendable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeftQuarter
    case topRightQuarter
    case bottomLeftQuarter
    case bottomRightQuarter
    case maximize
    case center

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftHalf: "Snap Left Half"
        case .rightHalf: "Snap Right Half"
        case .topHalf: "Snap Top Half"
        case .bottomHalf: "Snap Bottom Half"
        case .topLeftQuarter: "Snap Top Left Quarter"
        case .topRightQuarter: "Snap Top Right Quarter"
        case .bottomLeftQuarter: "Snap Bottom Left Quarter"
        case .bottomRightQuarter: "Snap Bottom Right Quarter"
        case .maximize: "Maximize Window"
        case .center: "Center Window"
        }
    }

    var subtitle: String {
        switch self {
        case .leftHalf: "Resize active window to the left 50%"
        case .rightHalf: "Resize active window to the right 50%"
        case .topHalf: "Resize active window to the top 50%"
        case .bottomHalf: "Resize active window to the bottom 50%"
        case .topLeftQuarter: "Resize active window to the top-left quarter"
        case .topRightQuarter: "Resize active window to the top-right quarter"
        case .bottomLeftQuarter: "Resize active window to the bottom-left quarter"
        case .bottomRightQuarter: "Resize active window to the bottom-right quarter"
        case .maximize: "Fill the visible screen area"
        case .center: "Center active window on the current display"
        }
    }

    var symbolName: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeftQuarter: "rectangle.inset.topleft.filled"
        case .topRightQuarter: "rectangle.inset.topright.filled"
        case .bottomLeftQuarter: "rectangle.inset.bottomleft.filled"
        case .bottomRightQuarter: "rectangle.inset.bottomright.filled"
        case .maximize: "arrow.up.left.and.arrow.down.right.square"
        case .center: "rectangle.center.inset.filled"
        }
    }

    var keywords: [String] {
        switch self {
        case .leftHalf: ["snap", "left", "half", "tile", "window", "west"]
        case .rightHalf: ["snap", "right", "half", "tile", "window", "east"]
        case .topHalf: ["snap", "top", "upper", "half", "tile", "window", "north"]
        case .bottomHalf: ["snap", "bottom", "lower", "half", "tile", "window", "south"]
        case .topLeftQuarter: ["snap", "top", "left", "quarter", "corner", "tl", "nw"]
        case .topRightQuarter: ["snap", "top", "right", "quarter", "corner", "tr", "ne"]
        case .bottomLeftQuarter: ["snap", "bottom", "left", "quarter", "corner", "bl", "sw"]
        case .bottomRightQuarter: ["snap", "bottom", "right", "quarter", "corner", "br", "se"]
        case .maximize: ["snap", "maximize", "full", "fill", "expand", "zoom", "window"]
        case .center: ["snap", "center", "middle", "window"]
        }
    }

    /// Computes the target frame in AppKit screen coordinates (bottom-left origin, Y pointing up).
    func targetAppKitFrame(in visibleFrame: CGRect, currentWindowSize: CGSize? = nil) -> CGRect {
        let halfWidth = (visibleFrame.width / 2).rounded(.down)
        let rightWidth = visibleFrame.width - halfWidth
        let halfHeight = (visibleFrame.height / 2).rounded(.down)
        let topHeight = visibleFrame.height - halfHeight

        let rect: CGRect = switch self {
        case .leftHalf:
            CGRect(x: visibleFrame.minX, y: visibleFrame.minY, width: halfWidth, height: visibleFrame.height)
        case .rightHalf:
            CGRect(x: visibleFrame.minX + halfWidth, y: visibleFrame.minY, width: rightWidth, height: visibleFrame.height)
        case .topHalf:
            CGRect(x: visibleFrame.minX, y: visibleFrame.minY + halfHeight, width: visibleFrame.width, height: topHeight)
        case .bottomHalf:
            CGRect(x: visibleFrame.minX, y: visibleFrame.minY, width: visibleFrame.width, height: halfHeight)
        case .topLeftQuarter:
            CGRect(x: visibleFrame.minX, y: visibleFrame.minY + halfHeight, width: halfWidth, height: topHeight)
        case .topRightQuarter:
            CGRect(x: visibleFrame.minX + halfWidth, y: visibleFrame.minY + halfHeight, width: rightWidth, height: topHeight)
        case .bottomLeftQuarter:
            CGRect(x: visibleFrame.minX, y: visibleFrame.minY, width: halfWidth, height: halfHeight)
        case .bottomRightQuarter:
            CGRect(x: visibleFrame.minX + halfWidth, y: visibleFrame.minY, width: rightWidth, height: halfHeight)
        case .maximize:
            visibleFrame
        case .center:
            centeredFrame(in: visibleFrame, currentWindowSize: currentWindowSize)
        }

        return CGRect(
            x: rect.origin.x.rounded(),
            y: rect.origin.y.rounded(),
            width: max(1, rect.size.width.rounded()),
            height: max(1, rect.size.height.rounded())
        )
    }

    private func centeredFrame(in visibleFrame: CGRect, currentWindowSize: CGSize?) -> CGRect {
        let width: CGFloat
        let height: CGFloat
        if let currentWindowSize, currentWindowSize.width > 0, currentWindowSize.height > 0 {
            width = min(currentWindowSize.width, visibleFrame.width)
            height = min(currentWindowSize.height, visibleFrame.height)
        } else {
            width = (visibleFrame.width * 0.72).rounded()
            height = (visibleFrame.height * 0.76).rounded()
        }
        let originX = visibleFrame.minX + (visibleFrame.width - width) / 2
        let originY = visibleFrame.minY + (visibleFrame.height - height) / 2
        return CGRect(x: originX, y: originY, width: width, height: height)
    }
}

/// Pre-indexed search metadata computed once per entry so keystroke filtering performs zero
/// per-item lowercasing, regex matching, or word-splitting allocations.
struct SearchMetadata: Hashable, Sendable {
    let lowerTitle: String
    let titleUTF8: [UInt8]
    let words: [String]
    let initials: String
    let lowerKeywords: [String]

    init(title: String, keywords: [String]) {
        let lower = title.lowercased()
        self.lowerTitle = lower
        self.titleUTF8 = Array(lower.utf8)
        let splitWords = lower.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        self.words = splitWords
        self.initials = String(splitWords.compactMap(\.first))
        self.lowerKeywords = keywords.map { $0.lowercased() }
    }
}

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: String { standardizedPath }
    let standardizedPath: String
    let name: String
    let url: URL
    let bundleIdentifier: String?
    var aliases: [String]
    var isRunning: Bool
    let searchMetadata: SearchMetadata

    init(
        name: String,
        url: URL,
        bundleIdentifier: String?,
        aliases: [String] = [],
        isRunning: Bool = false
    ) {
        self.standardizedPath = url.standardizedFileURL.path
        self.name = name
        self.url = url
        self.bundleIdentifier = bundleIdentifier
        self.aliases = aliases
        self.isRunning = isRunning
        var kw = aliases
        if let bundleIdentifier { kw.append(bundleIdentifier) }
        self.searchMetadata = SearchMetadata(title: name, keywords: kw)
    }

    static func == (lhs: InstalledApp, rhs: InstalledApp) -> Bool {
        lhs.standardizedPath == rhs.standardizedPath
            && lhs.name == rhs.name
            && lhs.bundleIdentifier == rhs.bundleIdentifier
            && lhs.aliases == rhs.aliases
            && lhs.isRunning == rhs.isRunning
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(standardizedPath)
        hasher.combine(name)
        hasher.combine(bundleIdentifier)
        hasher.combine(aliases)
        hasher.combine(isRunning)
    }
}

enum LauncherItem: Identifiable, Equatable, Sendable {
    case calculation(expression: String, result: String)
    case openURL(display: String, url: URL)
    case quickAction(LauncherQuickAction, subtitle: String? = nil, badge: String? = nil)
    case clipboardSnippet(id: UUID, preview: String, content: String, sourceApp: String?)
    case app(InstalledApp)
    case snap(WindowSnapAction)
    case webSearch(query: String)

    var id: String {
        switch self {
        case .calculation(let expr, _): "calc:\(expr)"
        case .openURL(_, let url): "url:\(url.absoluteString)"
        case .quickAction(let action, _, _): "quick:\(action.rawValue)"
        case .clipboardSnippet(let id, _, _, _): "clip:\(id.uuidString)"
        case .app(let app): "app:\(app.id)"
        case .snap(let action): "snap:\(action.rawValue)"
        case .webSearch(let query): "web:\(query)"
        }
    }

    var title: String {
        switch self {
        case .calculation(_, let result): "= \(result)"
        case .openURL(let display, _): "Open \(display)"
        case .quickAction(let action, _, _): action.title
        case .clipboardSnippet(_, let preview, _, _): preview
        case .app(let app): app.name
        case .snap(let action): action.title
        case .webSearch(let query): "Search Web for \"\(query)\""
        }
    }

    var subtitle: String {
        switch self {
        case .calculation(let expr, _):
            return "\(expr) — press Return to copy result"
        case .openURL(_, let url):
            return url.absoluteString
        case .quickAction(let action, let customSubtitle, _):
            return customSubtitle ?? action.defaultSubtitle
        case .clipboardSnippet(_, _, _, let sourceApp):
            return sourceApp.map { "Paste from \($0)" } ?? "Paste from Clipboard History"
        case .app(let app):
            return app.isRunning ? "Running" : "Application"
        case .snap(let action):
            return action.subtitle
        case .webSearch:
            return "Open in default browser"
        }
    }

    var categoryLabel: String {
        switch self {
        case .calculation: "Math"
        case .openURL: "Link"
        case .quickAction(_, _, let badge): badge ?? "Tool"
        case .clipboardSnippet: "Clipboard"
        case .app(let app): app.isRunning ? "Running" : "App"
        case .snap: "Window"
        case .webSearch: "Web"
        }
    }
}

enum LauncherSearchEngine {
    private static let quickActionMeta: [(action: LauncherQuickAction, meta: SearchMetadata)] =
        LauncherQuickAction.allCases.map { ($0, SearchMetadata(title: $0.title, keywords: $0.keywords)) }

    private static let snapActionMeta: [WindowSnapAction: SearchMetadata] = Dictionary(
        uniqueKeysWithValues: WindowSnapAction.allCases.map {
            ($0, SearchMetadata(title: $0.title, keywords: $0.keywords))
        }
    )

    static func filter(
        query: String,
        apps: [InstalledApp],
        actions: [WindowSnapAction] = WindowSnapAction.allCases,
        usageCounts: [String: Int] = [:],
        recentAppPaths: [String] = [],
        clipboardShortcut: String? = nil,
        clipboardEntries: [ClipboardEntry] = [],
        limit: Int = 14
    ) -> [LauncherItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return defaultItems(
                apps: apps,
                usageCounts: usageCounts,
                recentAppPaths: recentAppPaths,
                clipboardShortcut: clipboardShortcut,
                clipboardEntries: clipboardEntries
            )
        }

        let needle = trimmed.lowercased()
        let needleUTF8 = Array(needle.utf8)
        let hasSpace = needle.utf8.contains(0x20)
        let tokens: [String] = hasSpace ? needle.split(whereSeparator: \.isWhitespace).map(String.init) : []

        let recentRankMap: [String: Int] = recentAppPaths.isEmpty ? [:] : Dictionary(
            recentAppPaths.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        var scored: [(item: LauncherItem, score: Int)] = []
        scored.reserveCapacity(min(limit + 8, apps.count + 8))

        if let calculated = evaluateMathIfApplicable(trimmed) {
            scored.append((.calculation(expression: trimmed, result: calculated), 2_200))
        }

        if let directURL = parseDirectURLIfApplicable(trimmed) {
            scored.append((.openURL(display: trimmed, url: directURL), 1_900))
        }

        for app in apps {
            if let baseScore = matchScore(
                needle: needle,
                needleUTF8: needleUTF8,
                tokens: tokens,
                hasSpace: hasSpace,
                meta: app.searchMetadata
            ) {
                let item = LauncherItem.app(app)
                let runningBonus = app.isRunning ? 45 : 0
                let recencyBonus = recentRankMap[app.id].map { max(0, 60 - $0 * 5) } ?? 0
                let frecencyBonus = min(140, (usageCounts[item.id] ?? 0) * 20)
                scored.append((item, baseScore + runningBonus + recencyBonus + frecencyBonus))
            }
        }

        let latestClip = clipboardEntries.first?.previewText.replacingOccurrences(of: "\n", with: " ")
        for entry in quickActionMeta {
            if let baseScore = matchScore(
                needle: needle,
                needleUTF8: needleUTF8,
                tokens: tokens,
                hasSpace: hasSpace,
                meta: entry.meta
            ) {
                let subtitle: String? = (entry.action == .clipboardHistory && latestClip != nil)
                    ? "Latest: \(latestClip!)"
                    : nil
                let badge: String? = (entry.action == .clipboardHistory) ? clipboardShortcut : nil
                let item = LauncherItem.quickAction(entry.action, subtitle: subtitle, badge: badge)
                let frecencyBonus = min(100, (usageCounts[item.id] ?? 0) * 18)
                scored.append((item, baseScore + frecencyBonus))
            }
        }

        for action in actions {
            guard let meta = snapActionMeta[action] else { continue }
            if let baseScore = matchScore(
                needle: needle,
                needleUTF8: needleUTF8,
                tokens: tokens,
                hasSpace: hasSpace,
                meta: meta
            ) {
                let item = LauncherItem.snap(action)
                let frecencyBonus = min(100, (usageCounts[item.id] ?? 0) * 16)
                scored.append((item, baseScore - 20 + frecencyBonus))
            }
        }

        if needleUTF8.count >= 2 && !clipboardEntries.isEmpty {
            var matchedClips = 0
            for entry in clipboardEntries {
                guard matchedClips < 3 else { break }
                let preview = entry.previewText.replacingOccurrences(of: "\n", with: " ")
                if preview.localizedCaseInsensitiveContains(needle) {
                    let clipped = preview.count > 72 ? String(preview.prefix(72)) + "…" : preview
                    scored.append((
                        .clipboardSnippet(
                            id: entry.id,
                            preview: clipped,
                            content: entry.content,
                            sourceApp: entry.sourceAppName
                        ),
                        490 - matchedClips * 15
                    ))
                    matchedClips += 1
                }
            }
        }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.item.title.localizedCaseInsensitiveCompare(rhs.item.title) == .orderedAscending
        }

        var results = Array(scored.prefix(limit).map(\.item))
        if trimmed.count >= 2, !results.contains(where: { if case .calculation = $0 { return true }; return false }) {
            if results.count < limit {
                results.append(.webSearch(query: trimmed))
            }
        }
        return results
    }

    /// Clean, curated default view when the user opens Cmd+Space without typing yet:
    /// shows only the apps the user actually uses (recent + running + frequent) and Clipboard History.
    private static func defaultItems(
        apps: [InstalledApp],
        usageCounts: [String: Int],
        recentAppPaths: [String],
        clipboardShortcut: String?,
        clipboardEntries: [ClipboardEntry]
    ) -> [LauncherItem] {
        let recentRankMap: [String: Int] = recentAppPaths.isEmpty ? [:] : Dictionary(
            recentAppPaths.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        let ownBundleID = Bundle.main.bundleIdentifier
        var topApps: [(app: InstalledApp, score: Int)] = []
        topApps.reserveCapacity(apps.count)

        for app in apps where app.bundleIdentifier != ownBundleID {
            let usage = usageCounts["app:\(app.id)"] ?? 0
            let recentScore = recentRankMap[app.id].map { $0 < 24 ? (24 - $0) * 12 : 0 } ?? 0
            let score = usage * 30 + recentScore + (app.isRunning ? 25 : 0)
            topApps.append((app, score))
        }

        topApps.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.app.name.localizedCaseInsensitiveCompare(rhs.app.name) == .orderedAscending
        }

        var items: [LauncherItem] = topApps.prefix(6).map { .app($0.app) }

        let latestClip = clipboardEntries.first?.previewText
            .replacingOccurrences(of: "\n", with: " ")
        let clipSubtitle: String? = latestClip.map { clip in
            let compact = clip.count > 56 ? String(clip.prefix(56)) + "…" : clip
            return "Latest: \(compact)"
        }
        items.append(.quickAction(.clipboardHistory, subtitle: clipSubtitle, badge: clipboardShortcut))
        return items
    }

    static func webSearchURL(for query: String) -> URL? {
        var components = URLComponents(string: "https://www.google.com/search")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        // A literal + means a space in a query string, so "C++" needs it encoded too.
        let encoded = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encoded
        return components?.url
    }

    /// File extensions that look like web addresses, such as report.pdf or node.js.
    private static let fileExtensions: Set<String> = [
        "pdf", "txt", "rtf", "csv", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "key", "numbers",
        "png", "jpg", "jpeg", "gif", "heic", "svg", "mov", "wav", "dmg", "pkg",
        "js", "ts", "jsx", "tsx", "json", "html", "css", "swift", "java", "xml", "yml", "yaml"
    ]

    /// Zero-regex URL detector for clean domain inputs (e.g. "github.com", "https://apple.com").
    static func parseDirectURLIfApplicable(_ input: String) -> URL? {
        let bytes = Array(input.utf8)
        guard bytes.count >= 4, bytes.contains(0x2E), !bytes.contains(0x20) else { return nil }

        if input.hasPrefix("http://") || input.hasPrefix("https://")
            || input.hasPrefix("HTTP://") || input.hasPrefix("HTTPS://") {
            guard let url = URL(string: input), let host = url.host, !host.isEmpty else { return nil }
            return url
        }

        // Validate host part before optional '/'
        let slashIndex = bytes.firstIndex(of: 0x2F) ?? bytes.count
        guard slashIndex >= 3 else { return nil }
        let hostBytes = bytes[0..<slashIndex]
        guard hostBytes.first != 0x2E, hostBytes.last != 0x2E,
              hostBytes.first != 0x2D, hostBytes.last != 0x2D else { return nil }

        var dotCount = 0
        var prevWasDot = false
        for b in hostBytes {
            let isAlphaNum = (b >= 0x61 && b <= 0x7A) || (b >= 0x41 && b <= 0x5A) || (b >= 0x30 && b <= 0x39)
            if b == 0x2E {
                if prevWasDot { return nil }
                dotCount += 1
                prevWasDot = true
            } else if isAlphaNum || b == 0x2D {
                prevWasDot = false
            } else {
                return nil
            }
        }
        guard dotCount >= 1 else { return nil }
        // Require a TLD of at least 2 letters so decimals like "1.5" aren't treated as URLs.
        if let lastDot = hostBytes.lastIndex(of: 0x2E) {
            let tld = hostBytes[(lastDot + 1)..<hostBytes.endIndex]
            guard tld.count >= 2, tld.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x41 && $0 <= 0x5A) }) else {
                return nil
            }
            if slashIndex == bytes.count, fileExtensions.contains(String(decoding: tld, as: UTF8.self).lowercased()) {
                return nil
            }
        }
        return URL(string: "https://\(input)")
    }

    private static func matchScore(
        needle: String,
        needleUTF8: [UInt8],
        tokens: [String],
        hasSpace: Bool,
        meta: SearchMetadata
    ) -> Int? {
        if meta.lowerTitle == needle { return 1_000 }
        if meta.lowerTitle.hasPrefix(needle) { return 880 - min(40, meta.titleUTF8.count - needleUTF8.count) }
        if meta.words.contains(where: { $0.hasPrefix(needle) }) { return 760 }

        if !hasSpace && needleUTF8.count >= 2 {
            if meta.initials == needle { return 720 }
            if meta.initials.hasPrefix(needle) { return 690 }
        }

        if meta.lowerTitle.contains(needle) { return 630 }

        if tokens.count > 1 {
            var allMatched = true
            var titleHits = 0
            for token in tokens {
                if meta.lowerTitle.contains(token) {
                    titleHits += 1
                } else if !meta.lowerKeywords.contains(where: { $0.contains(token) }) {
                    allMatched = false
                    break
                }
            }
            if allMatched {
                return 560 + titleHits * 35
            }
        }

        for kw in meta.lowerKeywords {
            if kw == needle { return 540 }
        }
        for kw in meta.lowerKeywords {
            if kw.hasPrefix(needle) { return 480 }
        }
        for kw in meta.lowerKeywords {
            if kw.contains(needle) { return 410 }
        }

        return fuzzySubsequenceScore(needle: needleUTF8, haystack: meta.titleUTF8)
    }

    private static func fuzzySubsequenceScore(needle: [UInt8], haystack: [UInt8]) -> Int? {
        let nCount = needle.count
        let hCount = haystack.count
        guard nCount > 0, nCount <= hCount else { return nil }

        var nIdx = 0
        var score = 240
        var lastMatchIdx = -2

        for hIdx in 0..<hCount {
            if haystack[hIdx] == needle[nIdx] {
                if hIdx == lastMatchIdx + 1 {
                    score += 22
                }
                if hIdx == 0 || !isASCIIAlphaNum(haystack[hIdx - 1]) {
                    score += 28
                }
                lastMatchIdx = hIdx
                nIdx += 1
                if nIdx == nCount {
                    return min(460, score)
                }
            }
        }

        return nil
    }

    @inline(__always)
    private static func isASCIIAlphaNum(_ b: UInt8) -> Bool {
        (b >= 0x61 && b <= 0x7A) || (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A)
    }

    /// Total, crash-proof, zero-regex recursive-descent arithmetic evaluator.
    /// Supports +, -, *, /, unary +/-, parentheses, and decimals. Never throws Obj-C exceptions.
    static func evaluateMathIfApplicable(_ input: String) -> String? {
        let bytes = Array(input.utf8)
        guard !bytes.isEmpty else { return nil }

        var hasOperator = false
        var hasDigit = false
        for b in bytes {
            switch b {
            case 0x30...0x39: hasDigit = true
            case 0x2B, 0x2D, 0x2A, 0x2F: hasOperator = true
            case 0x2E, 0x28, 0x29, 0x20: break
            default: return nil
            }
        }
        guard hasOperator && hasDigit, !looksLikeDateOrPhoneNumber(bytes) else { return nil }

        var parser = MathParser(bytes: bytes)
        guard let value = parser.parseExpression(), parser.isAtEnd, value.isFinite else {
            return nil
        }

        return formatMathResult(value)
    }

    /// 2026-12-15 and 416-555-0199 are not subtractions; 10 - 3 - 2 is.
    private static func looksLikeDateOrPhoneNumber(_ bytes: [UInt8]) -> Bool {
        let groups = bytes.split(separator: 0x2D, omittingEmptySubsequences: false)
        return groups.count >= 3
            && groups.allSatisfy { !$0.isEmpty && $0.allSatisfy { (0x30...0x39).contains($0) } }
            && groups.contains { $0.count >= 3 || $0.first == 0x30 }
    }

    private static func formatMathResult(_ value: Double) -> String {
        let normalized = value == 0 ? 0.0 : value // avoid "-0"
        let rounded = normalized.rounded()
        if abs(normalized - rounded) < 1e-9, abs(rounded) < 1e15, rounded != 0 || normalized == 0 {
            let intVal = Int64(rounded)
            return formatGroupedInteger(intVal)
        }
        return String(format: "%.10g", normalized)
    }

    private static func formatGroupedInteger(_ value: Int64) -> String {
        let negative = value < 0
        let digits = Array(String(negative ? -value : value))
        guard digits.count > 3 else {
            return negative ? "-\(String(digits))" : String(digits)
        }
        var out = ""
        out.reserveCapacity(digits.count + digits.count / 3 + 1)
        if negative { out.append("-") }
        for (i, ch) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 {
                out.append(",")
            }
            out.append(ch)
        }
        return out
    }
}

/// Pure Swift recursive-descent parser for arithmetic expressions.
/// Grammar:
///   expr   := term (('+' | '-') term)*
///   term   := unary (('*' | '/') unary)*
///   unary  := ('+' | '-') unary | primary
///   primary := number | '(' expr ')'
private struct MathParser {
    let bytes: [UInt8]
    var index: Int = 0
    var depth: Int = 0
    private static let maxDepth = 64

    var isAtEnd: Bool {
        mutating get {
            skipSpaces()
            return index >= bytes.count
        }
    }

    private mutating func skipSpaces() {
        while index < bytes.count && bytes[index] == 0x20 {
            index += 1
        }
    }

    mutating func parseExpression() -> Double? {
        guard var lhs = parseTerm() else { return nil }
        while true {
            skipSpaces()
            guard index < bytes.count else { break }
            let op = bytes[index]
            if op == 0x2B || op == 0x2D {
                index += 1
                guard let rhs = parseTerm() else { return nil }
                lhs = (op == 0x2B) ? (lhs + rhs) : (lhs - rhs)
                guard lhs.isFinite else { return nil }
            } else {
                break
            }
        }
        return lhs
    }

    private mutating func parseTerm() -> Double? {
        guard var lhs = parseUnary() else { return nil }
        while true {
            skipSpaces()
            guard index < bytes.count else { break }
            let op = bytes[index]
            if op == 0x2A || op == 0x2F {
                index += 1
                guard let rhs = parseUnary() else { return nil }
                if op == 0x2F {
                    guard rhs != 0 else { return nil }
                    lhs /= rhs
                } else {
                    lhs *= rhs
                }
                guard lhs.isFinite else { return nil }
            } else {
                break
            }
        }
        return lhs
    }

    private mutating func parseUnary() -> Double? {
        skipSpaces()
        guard index < bytes.count else { return nil }
        let b = bytes[index]
        if b == 0x2B || b == 0x2D {
            depth += 1
            guard depth <= Self.maxDepth else { return nil }
            index += 1
            // Reject consecutive identical binary-looking "++" unless clearly unary after '(' or start
            guard let val = parseUnary() else { return nil }
            depth -= 1
            return b == 0x2D ? -val : val
        }
        return parsePrimary()
    }

    private mutating func parsePrimary() -> Double? {
        skipSpaces()
        guard index < bytes.count else { return nil }
        if bytes[index] == 0x28 { // '('
            depth += 1
            guard depth <= Self.maxDepth else { return nil }
            index += 1
            guard let inner = parseExpression() else { return nil }
            skipSpaces()
            guard index < bytes.count && bytes[index] == 0x29 else { return nil } // ')'
            index += 1
            depth -= 1
            return inner
        }
        return parseNumber()
    }

    private mutating func parseNumber() -> Double? {
        skipSpaces()
        let start = index
        var sawDigit = false
        var sawDot = false
        while index < bytes.count {
            let b = bytes[index]
            if b >= 0x30 && b <= 0x39 {
                sawDigit = true
                index += 1
            } else if b == 0x2E {
                if sawDot { return nil } // reject "1..2" or "1.2.3"
                sawDot = true
                index += 1
            } else {
                break
            }
        }
        guard sawDigit else { return nil }
        let slice = String(decoding: bytes[start..<index], as: UTF8.self)
        return Double(slice)
    }
}
