import SwiftUI

/// Lists the apps with menu bar icons and gives each its own spacing.
struct AppIconSpacingSection: View {
    @ObservedObject var service: AppIconSpacingService
    var canFindApps: Bool

    var body: some View {
        Section {
            if !canFindApps {
                Text("Allow Accessibility in Privacy to see which apps have menu bar icons.")
                    .foregroundStyle(.secondary)
            } else if service.apps.isEmpty {
                HStack(spacing: 8) {
                    if service.isScanning { ProgressView().controlSize(.small) }
                    Text(service.isScanning ? "Looking for menu bar icons…" : "No other apps have menu bar icons right now.")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(service.apps) { app in
                    AppIconSpacingRow(service: service, app: app)
                }
            }
            if let message = service.message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
        } header: {
            HStack {
                Text("Individual Apps")
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await service.refresh() } }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                    .help("Look for menu bar icons again")
                    .disabled(!canFindApps || service.isScanning)
            }
        } footer: {
            SettingsFooter("A change here affects one app and takes effect when it is reopened. Apps that set a fixed width for their icon ignore it.")
        }
        .task(id: canFindApps) {
            if canFindApps { await service.refresh() }
        }
    }
}

private struct AppIconSpacingRow: View {
    /// Spacing choices, in points. 16 is what macOS uses.
    private static let choices: [(title: String, value: Int)] = [
        ("Tightest", 0), ("Compact", 4), ("Snug", 8), ("macOS Standard", 16), ("Roomy", 24)
    ]

    @ObservedObject var service: AppIconSpacingService
    var app: MenuBarApp

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            SettingsRowText(title: app.name, detail: detail)
            Spacer(minLength: 12)
            if service.reopening.contains(app.id) {
                ProgressView().controlSize(.small)
            } else if service.waitingToReopen.contains(app.id) {
                Button("Reopen") { Task { await service.reopen(app) } }
                    .accessibilityLabel("Reopen \(app.name)")
            }
            if !app.isSandboxed {
                Picker("Spacing for \(app.name)", selection: Binding(
                    get: { app.spacing },
                    set: { service.setSpacing($0, for: app) }
                )) {
                    Text("Same as Others").tag(Int?.none)
                    Divider()
                    ForEach(Self.choices, id: \.value) { choice in
                        Text(choice.title).tag(Int?.some(choice.value))
                    }
                    if let spacing = app.spacing, !Self.choices.contains(where: { $0.value == spacing }) {
                        Text("\(spacing) pt").tag(Int?.some(spacing))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .padding(.vertical, 2)
    }

    private var detail: String? {
        if app.isSandboxed { return "Follows the spacing above. macOS protects this app's own settings." }
        return service.waitingToReopen.contains(app.id) ? "Reopen to see the change" : nil
    }
}
