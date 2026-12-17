import SwiftUI
import UniformTypeIdentifiers

struct QuickCaptureSettings: View {
    @ObservedObject var capture: QuickCapture
    let paused: Bool

    var body: some View {
        SettingsPage(section: .quickCapture) {
            Section {
                HStack {
                    SettingsToggle("Enable Quick Capture", detail: "Works independently of Clipboard History.", isOn: $capture.enabled)
                    Button("Take a Snip") { capture.capture() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!capture.enabled || paused)
                }
                SettingsRow(title: "Keyboard shortcut", detail: shortcutHint) {
                    ShortcutRecorderButton(shortcut: $capture.shortcut, defaultShortcut: .defaultCapture)
                }
            }
            Section {
                HStack(spacing: 8) {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in
                        let selected = mode == capture.mode
                        Button { capture.mode = mode } label: {
                            VStack(spacing: 8) {
                                Image(systemName: mode.symbol).font(.system(size: 24, weight: .medium))
                                    .foregroundStyle(selected ? Color.accentColor : .secondary).frame(height: 30)
                                Text(mode.label).font(.callout.weight(.medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 78)
                            .background(selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06), in: .rect(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2) }
                            .contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(.vertical, 4)
            } header: { Text("Start with") } footer: { SettingsFooter(modeHint) }
            Section {
                Picker("First markup tool", selection: $capture.initialTool) {
                    ForEach(CaptureTool.allCases, id: \.self) { tool in
                        Label(tool.rawValue, systemImage: tool.symbol).tag(tool)
                    }
                }
                Picker("Return key action", selection: $capture.destination) {
                    ForEach(CaptureDestination.allCases, id: \.self) { Text($0.action) }
                }.pickerStyle(.segmented)
                SettingsRow(title: "Save PNG files in", detail: capture.folder.path) {
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.canCreateDirectories = true
                        if panel.runModal() == .OK, let url = panel.url { capture.folder = url }
                    }
                }
            } header: { Text("Review and save") } footer: {
                SettingsFooter("Every snip opens in the editor. Return uses the highlighted action. Escape cancels without copying or saving.")
            }
        }
    }

    private var shortcutHint: String {
        if paused { return "Resume macMender to take a snip." }
        if capture.enabled && !capture.registered { return "Shortcut in use. Choose another or free it in Keyboard Settings." }
        return "Press Space while capturing to switch between Selection and Window."
    }

    private var modeHint: String {
        switch capture.mode {
        case .region: "Drag to select an area. Press Tab to move the toolbar out of the way."
        case .window: "Point at a window and click when the outline highlights it."
        case .screen: "Move the pointer to the display you want and click to capture it."
        case .all: "Click or press Return to combine all displays in one image."
        }
    }
}
