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

    static func from(event: NSEvent) -> CustomHotkey? {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        // Require at least one primary modifier (Control, Option, or Command) so plain typing isn't hijacked.
        guard !flags.intersection([.control, .option, .command]).isEmpty else {
            return nil
        }
        let code = UInt32(event.keyCode)
        let modifierOnlyCodes: Set<UInt32> = [
            UInt32(kVK_Command), UInt32(kVK_RightCommand),
            UInt32(kVK_Shift), UInt32(kVK_RightShift),
            UInt32(kVK_Option), UInt32(kVK_RightOption),
            UInt32(kVK_Control), UInt32(kVK_RightControl),
            UInt32(kVK_CapsLock), UInt32(kVK_Function)
        ]
        guard !modifierOnlyCodes.contains(code) else { return nil }

        var carbonMods: UInt32 = 0
        if flags.contains(.control) { carbonMods |= UInt32(controlKey) }
        if flags.contains(.option) { carbonMods |= UInt32(optionKey) }
        if flags.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        if flags.contains(.command) { carbonMods |= UInt32(cmdKey) }
        return CustomHotkey(keyCode: code, carbonModifiers: carbonMods)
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

enum LauncherShortcutPreset: String, CaseIterable, Identifiable, Sendable {
    case controlShiftSpace
    case optionShiftSpace
    case commandShiftSpace
    case commandSpace
    case optionSpace

    var id: String { rawValue }

    var title: String {
        switch self {
        case .controlShiftSpace: "Control + Shift + Space (⌃⇧ Space)"
        case .optionShiftSpace: "Option + Shift + Space (⌥⇧ Space)"
        case .commandShiftSpace: "Command + Shift + Space (⌘⇧ Space)"
        case .commandSpace: "Command + Space (⌘ Space)"
        case .optionSpace: "Option + Space (⌥ Space)"
        }
    }

    var displaySymbol: String {
        switch self {
        case .controlShiftSpace: "⌃⇧ Space"
        case .optionShiftSpace: "⌥⇧ Space"
        case .commandShiftSpace: "⌘⇧ Space"
        case .commandSpace: "⌘ Space"
        case .optionSpace: "⌥ Space"
        }
    }

    var keyCode: UInt32 {
        UInt32(kVK_Space)
    }

    var carbonModifiers: UInt32 {
        switch self {
        case .controlShiftSpace: UInt32(controlKey | shiftKey)
        case .optionShiftSpace: UInt32(optionKey | shiftKey)
        case .commandShiftSpace: UInt32(cmdKey | shiftKey)
        case .commandSpace: UInt32(cmdKey)
        case .optionSpace: UInt32(optionKey)
        }
    }

    var customHotkey: CustomHotkey {
        CustomHotkey(keyCode: keyCode, carbonModifiers: carbonModifiers)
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

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: String { url.standardizedFileURL.path }
    let name: String
    let url: URL
    let bundleIdentifier: String?
    var aliases: [String] = []
    var isRunning: Bool = false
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
        let tokens = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        let recentRankMap = Dictionary(
            recentAppPaths.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        var scored: [(item: LauncherItem, score: Int)] = []

        if let calculated = evaluateMathIfApplicable(trimmed) {
            scored.append((.calculation(expression: trimmed, result: calculated), 2_200))
        }

        if let directURL = parseDirectURLIfApplicable(trimmed) {
            scored.append((.openURL(display: trimmed, url: directURL), 1_900))
        }

        for app in apps {
            var keywords = app.aliases
            if let bundleID = app.bundleIdentifier {
                keywords.append(bundleID)
            }
            if let baseScore = matchScore(
                needle: needle,
                tokens: tokens,
                title: app.name,
                keywords: keywords
            ) {
                let item = LauncherItem.app(app)
                let runningBonus = app.isRunning ? 45 : 0
                let recencyBonus = recentRankMap[app.id].map { max(0, 60 - $0 * 5) } ?? 0
                let frecencyBonus = min(140, (usageCounts[item.id] ?? 0) * 20)
                scored.append((item, baseScore + runningBonus + recencyBonus + frecencyBonus))
            }
        }

        let latestClip = clipboardEntries.first?.previewText.replacingOccurrences(of: "\n", with: " ")
        for quick in LauncherQuickAction.allCases {
            if let baseScore = matchScore(
                needle: needle,
                tokens: tokens,
                title: quick.title,
                keywords: quick.keywords
            ) {
                let subtitle: String? = (quick == .clipboardHistory && latestClip != nil)
                    ? "Latest: \(latestClip!)"
                    : nil
                let badge: String? = (quick == .clipboardHistory) ? clipboardShortcut : nil
                let item = LauncherItem.quickAction(quick, subtitle: subtitle, badge: badge)
                let frecencyBonus = min(100, (usageCounts[item.id] ?? 0) * 18)
                scored.append((item, baseScore + frecencyBonus))
            }
        }

        for action in actions {
            if let baseScore = matchScore(
                needle: needle,
                tokens: tokens,
                title: action.title,
                keywords: action.keywords
            ) {
                let item = LauncherItem.snap(action)
                let frecencyBonus = min(100, (usageCounts[item.id] ?? 0) * 16)
                scored.append((item, baseScore - 20 + frecencyBonus))
            }
        }

        if needle.count >= 2 {
            var matchedClips = 0
            for entry in clipboardEntries {
                guard matchedClips < 3 else { break }
                let preview = entry.previewText.replacingOccurrences(of: "\n", with: " ")
                if preview.lowercased().contains(needle) {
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
    /// Window-snapping commands and system actions stay out of the way until searched.
    private static func defaultItems(
        apps: [InstalledApp],
        usageCounts: [String: Int],
        recentAppPaths: [String],
        clipboardShortcut: String?,
        clipboardEntries: [ClipboardEntry]
    ) -> [LauncherItem] {
        let recentRankMap = Dictionary(
            recentAppPaths.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        let ownBundleID = Bundle.main.bundleIdentifier
        let candidateApps = apps.filter { $0.bundleIdentifier != ownBundleID }

        let prioritizedApps = candidateApps.sorted { lhs, rhs in
            let lUsage = usageCounts["app:\(lhs.id)"] ?? 0
            let rUsage = usageCounts["app:\(rhs.id)"] ?? 0
            let lRecent = recentRankMap[lhs.id] ?? Int.max
            let rRecent = recentRankMap[rhs.id] ?? Int.max

            // Strong signal: recently used or frequently launched apps first.
            let lScore = lUsage * 30 + (lRecent < 24 ? (24 - lRecent) * 12 : 0) + (lhs.isRunning ? 25 : 0)
            let rScore = rUsage * 30 + (rRecent < 24 ? (24 - rRecent) * 12 : 0) + (rhs.isRunning ? 25 : 0)
            if lScore != rScore { return lScore > rScore }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        var items: [LauncherItem] = prioritizedApps.prefix(6).map(LauncherItem.app)

        let latestClip = clipboardEntries.first?.previewText
            .replacingOccurrences(of: "\n", with: " ")
        let clipSubtitle: String? = latestClip.map { clip in
            let compact = clip.count > 56 ? String(clip.prefix(56)) + "…" : clip
            return "Latest: \(compact)"
        }
        items.append(.quickAction(.clipboardHistory, subtitle: clipSubtitle, badge: clipboardShortcut))
        return items
    }

    private static func parseDirectURLIfApplicable(_ input: String) -> URL? {
        guard !input.contains(" "), input.contains(".") else { return nil }
        if input.lowercased().hasPrefix("http://") || input.lowercased().hasPrefix("https://") {
            guard let url = URL(string: input), url.host != nil else { return nil }
            return url
        }
        // Match clean domain-like inputs such as "github.com" or "docs.swift.org/swift-book".
        let pattern = #"^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+(/[^\s]*)?$"#
        guard input.range(of: pattern, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://\(input)")
    }

    private static func matchScore(
        needle: String,
        tokens: [String],
        title: String,
        keywords: [String]
    ) -> Int? {
        let lowerTitle = title.lowercased()
        let words = lowerTitle.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let lowerKeywords = keywords.map { $0.lowercased() }

        if lowerTitle == needle { return 1_000 }
        if lowerTitle.hasPrefix(needle) { return 880 - min(40, lowerTitle.count - needle.count) }
        if words.contains(where: { $0.hasPrefix(needle) }) { return 760 }

        if needle.count >= 2, !needle.contains(" ") {
            let initials = String(words.compactMap(\.first))
            if initials == needle { return 720 }
            if initials.hasPrefix(needle) { return 690 }
        }

        if lowerTitle.contains(needle) { return 630 }

        if tokens.count > 1 {
            let haystack = ([lowerTitle] + lowerKeywords).joined(separator: " ")
            if tokens.allSatisfy({ haystack.contains($0) }) {
                let titleHits = tokens.filter { lowerTitle.contains($0) }.count
                return 560 + titleHits * 35
            }
        }

        if lowerKeywords.contains(where: { $0 == needle }) { return 540 }
        if lowerKeywords.contains(where: { $0.hasPrefix(needle) }) { return 480 }
        if lowerKeywords.contains(where: { $0.contains(needle) }) { return 410 }

        if let fuzzyScore = fuzzySubsequenceScore(needle: needle, haystack: lowerTitle) {
            return fuzzyScore
        }

        return nil
    }

    private static func fuzzySubsequenceScore(needle: String, haystack: String) -> Int? {
        guard !needle.isEmpty, needle.count <= haystack.count else { return nil }
        let nChars = Array(needle)
        let hChars = Array(haystack)
        var nIdx = 0
        var score = 240
        var lastMatchIdx = -2

        for hIdx in hChars.indices {
            guard nIdx < nChars.count else { break }
            if hChars[hIdx] == nChars[nIdx] {
                if hIdx == lastMatchIdx + 1 {
                    score += 22
                }
                if hIdx == 0 || (!hChars[hIdx - 1].isLetter && !hChars[hIdx - 1].isNumber) {
                    score += 28
                }
                lastMatchIdx = hIdx
                nIdx += 1
            }
        }

        guard nIdx == nChars.count else { return nil }
        return min(460, score)
    }

    private static func evaluateMathIfApplicable(_ input: String) -> String? {
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/() ")
        guard input.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              input.contains(where: { "+-*/".contains($0) }),
              input.contains(where: \.isNumber) else {
            return nil
        }

        let compact = input.replacingOccurrences(of: " ", with: "")
        guard let first = compact.first, let last = compact.last,
              !"*/)".contains(first), !"+-*/(".contains(last) else {
            return nil
        }

        var depth = 0
        for ch in compact {
            if ch == "(" { depth += 1 }
            else if ch == ")" {
                depth -= 1
                if depth < 0 { return nil }
            }
        }
        guard depth == 0 else { return nil }

        let floatNormalized = compact.replacingOccurrences(
            of: #"(?<![\d.])(\d+)(?![\d.])"#,
            with: "$1.0",
            options: .regularExpression
        )

        let expression = NSExpression(format: floatNormalized)
        guard let number = expression.expressionValue(with: nil, context: nil) as? NSNumber else {
            return nil
        }
        let value = number.doubleValue
        guard value.isFinite else { return nil }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 6
        formatter.minimumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
