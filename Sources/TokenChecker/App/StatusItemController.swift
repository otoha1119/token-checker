import AppKit
import Observation
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let viewModel = UsageViewModel()
    private let languageStore = LanguageStore()
    private let launchAtLogin = LaunchAtLoginStore()

    private var pollingTask: Task<Void, Never>?
    private var observationTask: Task<Void, Never>?
    private var appearanceObservation: NSKeyValueObservation?
    private var observedPollingInterval: PollingInterval = .default

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        configureStatusButton()
        configurePopover()
        observedPollingInterval = viewModel.pollingInterval
        observeViewModel()
        startPolling()

        launchAtLogin.refresh()
        redrawStatusItem()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        pollingTask?.cancel()
        observationTask?.cancel()
        NotificationCenter.default.removeObserver(self)
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    func shutdownHandler() -> @Sendable () async -> Void {
        viewModel.makeShutdownHandler()
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.redrawStatusItem()
            }
        }
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: 320, height: 420)
        popover.contentViewController = NSHostingController(
            rootView: UsagePopoverView(
                viewModel: viewModel,
                languageStore: languageStore,
                launchAtLogin: launchAtLogin
            )
        )
    }

    private func observeViewModel() {
        observationTask?.cancel()
        observationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            withObservationTracking {
                _ = self.viewModel.snapshot
                _ = self.viewModel.isLoading
                _ = self.viewModel.pollingInterval
            } onChange: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.redrawStatusItem()
                    if self.observedPollingInterval != self.viewModel.pollingInterval {
                        self.observedPollingInterval = self.viewModel.pollingInterval
                        self.startPolling()
                    }
                    self.observeViewModel()
                }
            }
        }
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            await self.viewModel.runPollingLoop()
        }
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            redrawStatusItem()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            DispatchQueue.main.async { [weak self] in
                self?.redrawStatusItem()
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        redrawStatusItem()
    }

    @objc private func screenParametersChanged() {
        redrawStatusItem()
    }

    private func redrawStatusItem() {
        guard let button = statusItem.button else { return }
        let foreground = foregroundColor(for: button)
        let image = StatusItemImageRenderer.render(
            snapshot: viewModel.snapshot,
            foregroundColor: foreground
        )
        button.image = image
        statusItem.length = image.size.width
    }

    private func foregroundColor(for button: NSStatusBarButton) -> NSColor {
        if button.cell?.backgroundStyle == .emphasized {
            return .white
        }

        let appearance = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        return appearance == .darkAqua ? .white : .black
    }
}
