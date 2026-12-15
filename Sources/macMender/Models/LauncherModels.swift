import Carbon
import CoreGraphics
import Foundation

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
    case snap(WindowSnapAction)
    case app(InstalledApp)

    var id: String {
        switch self {
        case .calculation(let expr, _): "calc:\(expr)"
        case .snap(let action): "snap:\(action.rawValue)"
        case .app(let app): "app:\(app.id)"
        }
    }

    var title: String {
        switch self {
        case .calculation(_, let result): "= \(result)"
        case .snap(let action): action.title
        case .app(let app): app.name
        }
    }

    var subtitle: String {
        switch self {
        case .calculation(let expr, _):
            return "\(expr) — press Return to copy result"
        case .snap(let action):
            return action.subtitle
        case .app(let app):
            let folder = app.url.deletingLastPathComponent().path
            return app.isRunning ? "Running · \(folder)" : folder
        }
    }

    var categoryLabel: String {
        switch self {
        case .calculation: "Math"
        case .snap: "Window"
        case .app(let app): app.isRunning ? "Running" : "App"
        }
    }
}

enum LauncherSearchEngine {
    static func filter(
        query: String,
        apps: [InstalledApp],
        actions: [WindowSnapAction] = WindowSnapAction.allCases,
        usageCounts: [String: Int] = [:],
        limit: Int = 24
    ) -> [LauncherItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return defaultItems(apps: apps, actions: actions, usageCounts: usageCounts, limit: limit)
        }

        let needle = trimmed.lowercased()
        let tokens = needle.split(whereSeparator: \.isWhitespace).map(String.init)
        var scored: [(item: LauncherItem, score: Int)] = []

        if let calculated = evaluateMathIfApplicable(trimmed) {
            scored.append((.calculation(expression: trimmed, result: calculated), 2_000))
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
                let runningBonus = app.isRunning ? 35 : 0
                let frecencyBonus = min(120, (usageCounts[item.id] ?? 0) * 18)
                scored.append((item, baseScore + runningBonus + frecencyBonus))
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
                let frecencyBonus = min(120, (usageCounts[item.id] ?? 0) * 18)
                scored.append((item, baseScore + frecencyBonus))
            }
        }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.item.title.localizedCaseInsensitiveCompare(rhs.item.title) == .orderedAscending
        }

        return Array(scored.prefix(limit).map(\.item))
    }

    private static func defaultItems(
        apps: [InstalledApp],
        actions: [WindowSnapAction],
        usageCounts: [String: Int],
        limit: Int
    ) -> [LauncherItem] {
        // Show quick window snaps + running/most-used apps so empty search is immediately useful.
        let prioritizedApps = apps.sorted { lhs, rhs in
            let lUsage = usageCounts["app:\(lhs.id)"] ?? 0
            let rUsage = usageCounts["app:\(rhs.id)"] ?? 0
            if lUsage != rUsage { return lUsage > rUsage }
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        let quickSnaps: [WindowSnapAction] = [.leftHalf, .rightHalf, .maximize, .center, .topHalf, .bottomHalf]
        let remainingSnaps = actions.filter { !quickSnaps.contains($0) }

        var combined: [LauncherItem] = []
        combined.append(contentsOf: quickSnaps.filter { actions.contains($0) }.map(LauncherItem.snap))
        combined.append(contentsOf: prioritizedApps.prefix(12).map(LauncherItem.app))
        combined.append(contentsOf: remainingSnaps.map(LauncherItem.snap))
        return Array(combined.prefix(limit))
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

        // Acronym / initials match (e.g., "vsc" -> "Visual Studio Code", "ss" -> "System Settings")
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
                    score += 22 // consecutive character bonus
                }
                if hIdx == 0 || !hChars[hIdx - 1].isLetter && !hChars[hIdx - 1].isNumber {
                    score += 28 // word boundary bonus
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

        // Reject malformed trailing operators before passing to NSExpression.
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

        // Promote integer literals to doubles so division like 15 / 2 evaluates to 7.5 instead of 7.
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
