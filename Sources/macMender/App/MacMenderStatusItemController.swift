import AppKit
import Combine
import SwiftUI

@MainActor
final class MacMenderStatusItemController: NSObject {
    private static var statusItemAutosaveName: String { AppIdentity.statusItemAutosaveName }
    private static let statusItemImageSize = MacMenderStatusIcon.size

    private var statusItem: NSStatusItem?
    private let presenter = ControlPanelPresenter(width: MenuBarPopover.width, accessibilityLabel: "Quick Controls")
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
    }

    func frameInScreen() -> CGRect? {
        statusItem?.button?.window?.frame
    }

    @objc private func togglePopover() {
        presentQuickControls(toggle: true)
    }

    func showPopover() {
        presentQuickControls(toggle: false)
    }

    private func presentQuickControls(toggle: Bool) {
        guard let appModel, let window = statusItem?.button?.window else { return }
        let width = statusItem?.button?.image?.size.width ?? 22
        let offset = NSEvent.mouseLocation.x - window.frame.midX + width / 2
        let content = MenuBarPopover(
            appModel: appModel,
            openSettingsAction: { [weak self] in self?.openPreferences?() },
            closeAction: { [weak self] in self?.presenter.close() },
            showStats: toggle && width > Self.statusItemImageSize.width && offset > Self.statusItemImageSize.width
        )
        if toggle {
            presenter.toggle(content, below: window.frame, on: window.screen)
        } else {
            presenter.show(content, below: window.frame, on: window.screen)
        }
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let brandImage = MacMenderBrandAssets.statusItemImage
        let image = brandImage.copy() as? NSImage ?? brandImage
        image.isTemplate = true
        image.size = Self.statusItemImageSize
        if let stats = appModel?.stats, stats.layout.enabled, !stats.paused, let sample = stats.sample, !stats.layout.strip.isEmpty {
            let keys = stats.layout.order.filter(stats.layout.strip.contains)
            button.image = StatsWidget.strip(keys: keys, widgets: stats.layout.widgets ?? [:], sample: sample, history: stats.history,
                                             colours: stats.layout.colours ?? [:], bits: stats.layout.networkBits == true)
            button.toolTip = keys.map { $0.rawValue + "  " + sample.summary($0) }.joined(separator: "\n")
            button.setAccessibilityValue(button.toolTip)
        } else {
            button.image = image
            button.toolTip = AppIdentity.displayName
            button.setAccessibilityValue(nil)
        }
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
            imageWidth: statusItem.button?.image?.size.width ?? Self.statusItemImageSize.width,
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

        appModel.stats.$sample.combineLatest(appModel.stats.$layout)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateIcon()
                self?.updateStatusItemLength()
            }.store(in: &cancellables)

        appModel.menuBarSpacing.$currentValues
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItemLength()
            }
            .store(in: &cancellables)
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
