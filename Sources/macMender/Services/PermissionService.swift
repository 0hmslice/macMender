import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
// Xcode 26 lacks complete concurrency annotations for these Objective-C snapshots.
// This main-actor service only reads the returned content.
@preconcurrency import ScreenCaptureKit

@MainActor
final class PermissionService: ObservableObject {
    @Published private(set) var accessibility: PermissionState = .missing
    @Published private(set) var screenRecording: PermissionState = .missing
    @Published private(set) var inputMonitoring: PermissionState = .missing

    private var screenRecordingProbeTask: Task<Void, Never>?
    private var onboardingPollTask: Task<Void, Never>?

    var needsAttention: Bool {
        PermissionStatusPolicy.needsAttention(accessibility: accessibility)
    }

    func refresh() {
        accessibility = AXIsProcessTrusted() ? .granted : .missing
        inputMonitoring = CGPreflightListenEventAccess() ? .granted : .missing
        if CGPreflightScreenCaptureAccess() {
            screenRecordingProbeTask?.cancel()
            screenRecording = .granted
        } else {
            screenRecording = .missing
            probeScreenCaptureKitAccess()
        }
    }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
        refreshAccessibilityAfterTCCChange()
    }

    func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
        refreshScreenRecordingAfterTCCChange()
    }

    func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
        refreshInputMonitoringAfterTCCChange()
    }

    func openAccessibilitySettings() {
        openSettingsPane("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        refreshAccessibilityAfterTCCChange()
    }

    func openScreenRecordingSettings() {
        openSettingsPane("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        refreshScreenRecordingAfterTCCChange()
    }

    func openInputMonitoringSettings() {
        openSettingsPane("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
        refreshInputMonitoringAfterTCCChange()
    }

    func revealAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func startOnboardingPermissionPolling() {
        onboardingPollTask?.cancel()
        onboardingPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.refresh()
                if self.accessibility == .granted && self.screenRecording == .granted {
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func stopOnboardingPermissionPolling() {
        onboardingPollTask?.cancel()
        onboardingPollTask = nil
    }

    private func openSettingsPane(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }

    private func probeScreenCaptureKitAccess() {
        guard screenRecordingProbeTask == nil else { return }
        screenRecordingProbeTask = Task { @MainActor [weak self] in
            defer { self?.screenRecordingProbeTask = nil }

            do {
                let content = try await SCShareableContent.current
                guard !Task.isCancelled else { return }
                if !content.displays.isEmpty || !content.windows.isEmpty {
                    self?.screenRecording = .granted
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.screenRecording = .missing
            }
        }
    }

    private func refreshAccessibilityAfterTCCChange() {
        Task { @MainActor [weak self] in
            for delay in [0.3, 1.0, 2.0, 4.0] {
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                self?.refresh()
                if self?.accessibility == .granted {
                    return
                }
            }
        }
    }

    private func refreshScreenRecordingAfterTCCChange() {
        Task { @MainActor [weak self] in
            for delay in [0.25, 1.0, 2.0] {
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                self?.refresh()
            }
        }
    }

    private func refreshInputMonitoringAfterTCCChange() {
        Task { @MainActor [weak self] in
            for delay in [0.25, 1.0, 2.0] {
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                self?.inputMonitoring = CGPreflightListenEventAccess() ? .granted : .missing
            }
        }
    }
}
