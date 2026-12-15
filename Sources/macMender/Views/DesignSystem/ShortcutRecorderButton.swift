import AppKit
import Carbon
import SwiftUI

/// A lightweight, zero-dependency macOS shortcut recorder that captures any modifier + key combo
/// locally while recording (no Input Monitoring permission needed) and converts it to a Carbon CustomHotkey.
struct ShortcutRecorderButton: View {
    @Binding var shortcut: CustomHotkey
    var defaultShortcut: CustomHotkey
    var isDisabled: Bool = false

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? "Press shortcut…" : shortcut.displaySymbol)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(isRecording ? Color.accentColor : .primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(minWidth: 108)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.07))
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isRecording ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.6),
                                lineWidth: isRecording ? 1.5 : 1
                            )
                    }
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help(isRecording ? "Press a modifier + key combination, or Escape to cancel" : "Click to record a custom shortcut")

            if shortcut != defaultShortcut {
                Button {
                    stopRecording()
                    shortcut = defaultShortcut
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .help("Reset to default (\(defaultShortcut.displaySymbol))")
                .accessibilityLabel("Reset shortcut to default")
            }
        }
        .onDisappear {
            stopRecording()
        }
        .onChange(of: isDisabled) {
            if isDisabled {
                stopRecording()
            }
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }
            if let recorded = CustomHotkey.from(event: event) {
                shortcut = recorded
                stopRecording()
                return nil
            }
            NSSound.beep()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
