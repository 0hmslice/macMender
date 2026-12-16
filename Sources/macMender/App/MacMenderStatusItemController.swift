import AppKit
import Combine
import SwiftUI

@MainActor
final class MacMenderStatusItemController: NSObject {
    private static var statusItemAutosaveName: String { AppIdentity.statusItemAutosaveName }
    private static let statusItemImageSize = MacMenderStatusIcon.size

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private weak var appModel: AppModel?
    private var openPreferences: (() -> Void)?
    private var cancellables = Set<AnyCancellable>()

    func install(appModel: AppModel, openPreferences: @escaping () -> Void) {
        let shouldRebind = self.appModel !== appModel
        self.appModel = appModel
        self.openPreferences = openPreferences

        if statusItem == nil {
            migrateLegacyHardLeftPositionIfNeeded(autosaveName: Self.statusItemAutosaveName)
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = Self.statusItemAutosaveName
            item.button?.target = self
            item.button?.action = #selector(togglePopover)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            item.button?.toolTip = AppIdentity.displayName
            statusItem = item
        }

        updateIcon()
        updateStatusItemLength()
        if shouldRebind {
            bindSpacingUpdates(from: appModel)
        }
        rebuildPopover()
    }

    func frameInScreen() -> CGRect? {
        statusItem?.button?.window?.frame
    }

    @objc private func togglePopover() {
        guard statusItem?.button != nil else { return }
        if popover?.isShown == true {
            popover?.performClose(nil)
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let button = statusItem?.button else { return }
        rebuildPopover()
        popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover?.contentViewController?.view.window?.makeKey()
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let brandImage = MacMenderBrandAssets.statusItemImage
        let image = brandImage.copy() as? NSImage ?? brandImage
        image.isTemplate = true
        image.size = Self.statusItemImageSize
        button.image = image
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel(AppIdentity.displayName)
    }

    private func updateStatusItemLength() {
        guard let statusItem else { return }
        guard let spacingService = appModel?.menuBarSpacing,
              let spacingValue = Self.effectiveSpacingValue(
                for: spacingService.currentValues,
                strategy: spacingService.compatibilityStrategy
              ) else {
            statusItem.length = NSStatusItem.variableLength
            return
        }
        statusItem.length = Self.statusItemLength(
            imageWidth: Self.statusItemImageSize.width,
            spacingValue: spacingValue
        )
    }

    nonisolated static func statusItemLength(
        imageWidth: CGFloat,
        spacingValue: Int
    ) -> CGFloat {
        imageWidth + CGFloat(MenuBarSpacingPreference.clampedValue(spacingValue))
    }

    nonisolated static func effectiveSpacingValue(
        for values: MenuBarSpacingDefaultsValues,
        strategy: MenuBarSpacingCompatibilityStrategy
    ) -> Int? {
        if values.spacing == nil, values.selectionPadding == nil {
            return nil
        }
        return values.spacing
    }

    private func bindSpacingUpdates(from appModel: AppModel) {
        cancellables.removeAll()

        appModel.menuBarSpacing.$currentValues
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItemLength()
            }
            .store(in: &cancellables)
    }

    private func rebuildPopover() {
        guard let appModel else { return }
        let popover = popover ?? NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let controller = NSHostingController(
            rootView: MenuBarPopover(
                appModel: appModel,
                openSettingsAction: { [weak self] in self?.openPreferences?() },
                closeAction: { [weak self] in self?.popover?.performClose(nil) }
            )
        )
        // The popover takes its height from its content, so larger text is never clipped.
        controller.sizingOptions = [.preferredContentSize]
        popover.contentViewController = controller
        self.popover = popover
    }

    private func migrateLegacyHardLeftPositionIfNeeded(autosaveName: String) {
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        let migrationKey = "\(key) MigratedFromHardLeft"
        guard !UserDefaults.standard.bool(forKey: migrationKey),
              let position = UserDefaults.standard.object(forKey: key) as? Double,
              position <= 1 else {
            return
        }
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.set(true, forKey: migrationKey)
    }
}
