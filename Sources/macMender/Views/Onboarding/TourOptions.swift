import SwiftUI

struct TourCaptureOptions: View {
    @ObservedObject var capture: QuickCapture

    var body: some View {
        Section {
            SettingsToggle("Quick Capture", detail: "Press \(capture.shortcut.displaySymbol) to start. Escape cancels without copying or saving.",
                           isOn: $capture.enabled)
            Picker("Start with", selection: $capture.mode) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in Text(mode.label) }
            }.pickerStyle(.segmented)
            Picker("Return in the editor", selection: $capture.destination) {
                ForEach(CaptureDestination.allCases, id: \.self) { destination in Text(destination.action) }
            }.pickerStyle(.segmented)
        } footer: {
            SettingsFooter(capture.enabled && !capture.registered ? "Shortcut unavailable. Choose another in Quick Capture settings." :
                "Every snip opens for review. Change the shortcut, first tool and save folder in Quick Capture.")
        }
    }
}

struct TourStatsOptions: View {
    @ObservedObject var stats: MacStats
    var body: some View {
        Section {
            SettingsToggle("System Stats", detail: "Show live readings beside the M in the menu bar.", isOn: $stats.layout.enabled)
            Picker("Refresh every", selection: $stats.layout.interval) {
                ForEach([1, 2, 3, 5, 10, 30], id: \.self) { n in Text(n == 1 ? "1 second" : "\(n) seconds") }
            }
        } footer: {
            SettingsFooter("In System Stats, choose All readings to change every style and colour together. Classic Stats shows power, CPU, GPU, RAM and transfer rates.")
        }
    }
}

struct TourCleaningOptions: View {
    @ObservedObject var cleaner: MoleCleaner
    var body: some View {
        Section {
            HStack {
                SettingsIconTile(systemImage: CleanupArea.caches.symbol, tint: .blue)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Try a cache scan").fontWeight(.medium)
                    Text(summary).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Scan Caches") {
                    cleaner.area = .caches
                    cleaner.scan()
                }.disabled(cleaner.busy || !cleaner.selected.isEmpty || MoleCLI.executable == nil)
            }
            Label("Scan logs, Xcode builds and installers in Cleaning. Only installers need Downloads access.", systemImage: "folder")
                .font(.callout)
        } footer: {
            SettingsFooter("Mole Cleanup Preview estimates potential savings separately. You decide what to move to Trash.")
        }
    }

    private var summary: String {
        if MoleCLI.executable == nil { return "Optional. Install Mole with brew install mole to scan." }
        if cleaner.busy { return "Mole is working…" }
        if !cleaner.selected.isEmpty { return "Review your existing selection in Cleaning first." }
        if let scan = cleaner.results[.caches] {
            return scan.message ?? "\(scan.items.count) items for review in Cleaning. Nothing was moved."
        }
        return cleaner.notice ?? "Read-only. Nothing is selected or moved."
    }
}
