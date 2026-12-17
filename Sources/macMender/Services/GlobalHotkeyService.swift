import Carbon
import Foundation
import os

/// Lifecycle-safe Carbon global hotkey manager.
/// Shares a single Carbon EventHandlerRef across all registered hotkeys so global shortcuts
/// work with near-zero overhead and without triggering macOS Input Monitoring prompts.
@MainActor
final class GlobalHotkeyService {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.ryan.macMender", category: "GlobalHotkey")
    private let registry = CarbonHotKeyRegistry()

    var isRegistered: Bool {
        !registry.registeredIDs.isEmpty
    }

    func isRegistered(id: UInt32) -> Bool {
        registry.registeredIDs.contains(id)
    }

    /// Registers or replaces a global hotkey by numeric ID.
    @discardableResult
    func register(
        id: UInt32 = 1,
        keyCode: UInt32 = UInt32(kVK_Space),
        modifiers: UInt32 = UInt32(controlKey | shiftKey),
        onTrigger: @escaping @MainActor () -> Void
    ) -> Bool {
        do {
            try registry.register(id: id, keyCode: keyCode, modifiers: modifiers, onTrigger: onTrigger)
            logger.info("Registered hotkey id=\(id, privacy: .public) keyCode=\(keyCode, privacy: .public) modifiers=\(modifiers, privacy: .public)")
            return true
        } catch let error as CarbonHotKeyRegistrationError {
            logger.error("Failed to register hotkey id=\(id, privacy: .public) status=\(error.status, privacy: .public)")
            return false
        } catch {
            logger.error("Failed to register hotkey id=\(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func unregister(id: UInt32) {
        registry.unregister(id: id)
    }

    func unregister() {
        registry.unregisterAll()
    }
}

private struct CarbonHotKeyRegistrationError: Error {
    let status: OSStatus
}

/// Owns a single Carbon EventHandlerRef and all active EventHotKeyRefs, guaranteeing teardown in deinit.
private final class CarbonHotKeyRegistry {
    private final class DispatchBox: @unchecked Sendable {
        let signature: OSType
        private let lock = NSLock()
        private var handlers: [UInt32: @MainActor () -> Void] = [:]

        init(signature: OSType) {
            self.signature = signature
        }

        func setHandler(_ handler: (@MainActor () -> Void)?, for id: UInt32) {
            lock.lock()
            handlers[id] = handler
            lock.unlock()
        }

        func removeAll() {
            lock.lock()
            handlers.removeAll()
            lock.unlock()
        }

        func handler(for id: UInt32) -> (@MainActor () -> Void)? {
            lock.lock()
            defer { lock.unlock() }
            return handlers[id]
        }
    }

    // FourCharCode "MMND"
    private static let signature: OSType = 0x4D4D_4E44

    private var handlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private let dispatchBox = DispatchBox(signature: CarbonHotKeyRegistry.signature)

    var registeredIDs: Set<UInt32> {
        Set(hotKeyRefs.keys)
    }

    func register(
        id: UInt32,
        keyCode: UInt32,
        modifiers: UInt32,
        onTrigger: @escaping @MainActor () -> Void
    ) throws {
        unregister(id: id)
        try ensureEventHandlerInstalled()

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        dispatchBox.setHandler(onTrigger, for: id)

        var registeredRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &registeredRef
        )
        guard status == noErr, let registeredRef else {
            dispatchBox.setHandler(nil, for: id)
            throw CarbonHotKeyRegistrationError(status: status)
        }
        hotKeyRefs[id] = registeredRef
    }

    func unregister(id: UInt32) {
        if let ref = hotKeyRefs.removeValue(forKey: id) {
            UnregisterEventHotKey(ref)
        }
        dispatchBox.setHandler(nil, for: id)
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        dispatchBox.removeAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    deinit {
        unregisterAll()
    }

    private func ensureEventHandlerInstalled() throws {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var installed: EventHandlerRef?
        let userData = Unmanaged.passUnretained(dispatchBox).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.eventCallback,
            1,
            &eventType,
            userData,
            &installed
        )
        guard status == noErr else {
            throw CarbonHotKeyRegistrationError(status: status)
        }
        handlerRef = installed
    }

    private static let eventCallback: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else { return status }

        let box = Unmanaged<DispatchBox>.fromOpaque(userData).takeUnretainedValue()
        guard hotKeyID.signature == box.signature, let handler = box.handler(for: hotKeyID.id) else {
            return OSStatus(eventNotHandledErr)
        }

        // Claim the panel's keyboard focus before returning to the next key event.
        if Thread.isMainThread {
            MainActor.assumeIsolated { handler() }
        } else {
            Task { @MainActor in handler() }
        }
        return noErr
    }
}
