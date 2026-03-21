import AppKit
import SwiftUI

@MainActor
enum WindowOrganizerEnvironment {
    static let model = AppModel()
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let model = WindowOrganizerEnvironment.model
        model.setStatusMessage("Window Organizer is running in the menu bar.")

        let controller = StatusItemController(model: model)
        controller.install()
        statusItemController = controller

        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }
}

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()

    init(model: AppModel) {
        self.model = model
        super.init()
        menu.delegate = self
    }

    func install() {
        guard let button = statusItem.button else {
            return
        }

        button.image = NSImage(
            systemSymbolName: "macwindow.on.rectangle",
            accessibilityDescription: "Window Organizer"
        )
        button.image?.isTemplate = true
        button.toolTip = "Window Organizer"
        button.setAccessibilityLabel("Window Organizer")
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    @objc private func trackCurrentApp() {
        model.trackCurrentApp()
        rebuildMenu()
    }

    @objc private func restoreTrackedWindows() {
        model.restoreTrackedWindows()
        rebuildMenu()
    }

    @objc private func togglePauseTracking() {
        model.togglePauseTracking()
        rebuildMenu()
    }

    @objc private func requestAccessibilityPermission() {
        model.requestAccessibilityPermission()
        rebuildMenu()
    }

    @objc private func openAccessibilitySettings() {
        model.openAccessibilitySettings()
    }

    @objc private func openPreferences() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    @objc private func untrackApp(_ sender: NSMenuItem) {
        guard let trackedApp = sender.representedObject as? TrackedApp else {
            return
        }
        model.untrack(trackedApp)
        rebuildMenu()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let startupItem = NSMenuItem(title: "Window Organizer", action: nil, keyEquivalent: "")
        startupItem.isEnabled = false
        menu.addItem(startupItem)

        let messageItem = NSMenuItem(title: model.statusMessage, action: nil, keyEquivalent: "")
        messageItem.isEnabled = false
        menu.addItem(messageItem)

        menu.addItem(.separator())

        menu.addItem(NSMenuItem(
            title: "Track Current App",
            action: #selector(trackCurrentApp),
            keyEquivalent: ""
        ))

        let restoreItem = NSMenuItem(
            title: "Restore Tracked Windows",
            action: #selector(restoreTrackedWindows),
            keyEquivalent: ""
        )
        restoreItem.isEnabled = !model.trackedApps.isEmpty
        menu.addItem(restoreItem)

        let pauseTitle = model.trackingPaused ? "Resume Tracking" : "Pause Tracking"
        menu.addItem(NSMenuItem(
            title: pauseTitle,
            action: #selector(togglePauseTracking),
            keyEquivalent: ""
        ))

        menu.addItem(.separator())

        if model.trackedApps.isEmpty {
            let emptyItem = NSMenuItem(title: "No tracked apps", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        } else {
            for trackedApp in model.trackedApps {
                let item = NSMenuItem(
                    title: "Untrack \(trackedApp.appName)",
                    action: #selector(untrackApp(_:)),
                    keyEquivalent: ""
                )
                item.representedObject = trackedApp
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "Enable Accessibility Access",
            action: #selector(requestAccessibilityPermission),
            keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(
            title: "Open Accessibility Settings",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        ))

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "Preferences…",
            action: #selector(openPreferences),
            keyEquivalent: ""
        ))
        menu.addItem(NSMenuItem(
            title: "Quit",
            action: #selector(quit),
            keyEquivalent: ""
        ))

        for item in menu.items where item.action != nil {
            item.target = self
        }
    }
}

@main
struct WindowOrganizerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView(model: WindowOrganizerEnvironment.model)
        }
    }
}
