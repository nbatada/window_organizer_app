import AppKit
import Combine
import Foundation
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    private struct LastActiveApp {
        let bundleId: String
        let pid: pid_t
    }

    @Published private(set) var trackedApps: [TrackedApp] = []
    @Published var trackingPaused = false {
        didSet {
            persist()
        }
    }
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var statusMessage = "Window positions only change when you click Restore."
    @Published var launchAtLoginEnabled = false

    private let persistenceStore: PersistenceStore
    private let accessibilityService: AccessibilityWindowService
    private var suppressedBundles: Set<String> = []
    private var lastExternalApplication: LastActiveApp?
    private var notificationTokens: [NSObjectProtocol] = []

    init(
        persistenceStore: PersistenceStore = PersistenceStore(),
        accessibilityService: AccessibilityWindowService = AccessibilityWindowService()
    ) {
        self.persistenceStore = persistenceStore
        self.accessibilityService = accessibilityService

        let persistedState = persistenceStore.load()
        trackedApps = persistedState.trackedApps.sorted(by: Self.sortTrackedApps)
        trackingPaused = persistedState.appState.trackingPaused
        launchAtLoginEnabled = persistedState.appState.launchAtLoginEnabled
        accessibilityGranted = accessibilityService.isAccessibilityTrusted(prompt: false)
        refreshLaunchAtLoginState()
        registerWorkspaceObservers()
        restorePassiveObservationForTrackedApps()
    }

    deinit {
        accessibilityService.stopAllObserving()
        notificationTokens.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        notificationTokens.removeAll()
    }

    var trackedAppsDescription: String {
        trackedApps.isEmpty ? "No tracked apps yet." : "\(trackedApps.count) tracked app(s)"
    }

    var accessibilityStatusText: String {
        accessibilityGranted ? "Accessibility access is enabled." : "Accessibility access is required to track and restore windows."
    }

    func requestAccessibilityPermission() {
        accessibilityGranted = accessibilityService.isAccessibilityTrusted(prompt: true)
        statusMessage = accessibilityGranted ? "Accessibility access is ready." : "Grant Accessibility access in System Settings."
    }

    func openAccessibilitySettings() {
        accessibilityService.openAccessibilitySettings()
    }

    func refreshPermissions() {
        accessibilityGranted = accessibilityService.isAccessibilityTrusted(prompt: false)
    }

    func trackCurrentApp() {
        guard ensureSingleMonitor(), ensureAccessibility() else {
            return
        }

        guard let application = lastTrackableApplication(),
              let context = accessibilityService.context(for: application)
        else {
            statusMessage = "Select the app you want first, then open this menu."
            return
        }

        let trackedApp = TrackedApp(
            bundleId: context.bundleId,
            appName: context.appName,
            displayFingerprint: currentDisplayFingerprint(),
            frame: WindowFrame(rect: context.frame),
            trackingEnabled: true,
            lastUpdatedAt: Date()
        )
        upsertTrackedApp(trackedApp)
        startObservation(for: trackedApp, pid: context.pid)
        statusMessage = "Tracking \(trackedApp.appName). Manual moves are now remembered."
    }

    func restoreTrackedWindows() {
        guard ensureSingleMonitor(), ensureAccessibility() else {
            return
        }

        let visibleFrame = NSScreen.main?.visibleFrame ?? .zero
        var restoredCount = 0

        for trackedApp in trackedApps where trackedApp.trackingEnabled {
            let clampedFrame = FrameClamp.clamp(trackedApp.frame.cgRect, to: visibleFrame)
            suppressedBundles.insert(trackedApp.bundleId)
            let restored = accessibilityService.setFrame(clampedFrame, forBundleId: trackedApp.bundleId)
            scheduleSuppressionReset(for: trackedApp.bundleId)
            restoredCount += restored ? 1 : 0
        }

        statusMessage = restoredCount == 0
            ? "No tracked app windows were open to restore."
            : "Restored \(restoredCount) tracked window(s)."
    }

    func togglePauseTracking() {
        trackingPaused.toggle()
        statusMessage = trackingPaused ? "Tracking paused. Manual changes will not be remembered." : "Tracking resumed."
    }

    func untrack(_ trackedApp: TrackedApp) {
        trackedApps.removeAll { $0.bundleId == trackedApp.bundleId }
        accessibilityService.stopObserving(bundleId: trackedApp.bundleId)
        persist()
        statusMessage = "Stopped tracking \(trackedApp.appName)."
    }

    func setLaunchAtLogin(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                launchAtLoginEnabled = enabled
                persist()
                statusMessage = enabled ? "Launch at login enabled." : "Launch at login disabled."
            } catch {
                launchAtLoginEnabled = false
                persist()
                statusMessage = "Launch at login could not be changed from this build."
            }
        } else {
            launchAtLoginEnabled = false
            statusMessage = "Launch at login needs macOS 13 or newer."
        }
    }

    private func handleObservedFrameChange(bundleId: String, frame: CGRect) {
        guard !trackingPaused, !suppressedBundles.contains(bundleId) else {
            return
        }

        guard let index = trackedApps.firstIndex(where: { $0.bundleId == bundleId }) else {
            return
        }

        trackedApps[index].frame = WindowFrame(rect: frame)
        trackedApps[index].displayFingerprint = currentDisplayFingerprint()
        trackedApps[index].lastUpdatedAt = Date()
        trackedApps.sort(by: Self.sortTrackedApps)
        persist()
    }

    private func registerWorkspaceObservers() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter

        notificationTokens.append(
            workspaceCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleId = app.bundleIdentifier,
                      bundleId != Bundle.main.bundleIdentifier
                else {
                    return
                }

                let pid = app.processIdentifier

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.lastExternalApplication = LastActiveApp(bundleId: bundleId, pid: pid)
                    if let trackedApp = self.trackedApps.first(where: { $0.bundleId == bundleId }) {
                        self.startObservation(for: trackedApp, pid: pid)
                    }
                }
            }
        )

        notificationTokens.append(
            workspaceCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleId = app.bundleIdentifier
                else {
                    return
                }

                let pid = app.processIdentifier

                Task { @MainActor [weak self] in
                    guard let self,
                          let trackedApp = self.trackedApps.first(where: { $0.bundleId == bundleId })
                    else {
                        return
                    }

                    self.startObservation(for: trackedApp, pid: pid)
                }
            }
        )

        notificationTokens.append(
            workspaceCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleId = app.bundleIdentifier
                else {
                    return
                }

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.accessibilityService.stopObserving(bundleId: bundleId)
                    if self.lastExternalApplication?.bundleId == bundleId {
                        self.lastExternalApplication = nil
                    }
                }
            }
        )
    }

    private func restorePassiveObservationForTrackedApps() {
        for trackedApp in trackedApps where trackedApp.trackingEnabled {
            guard let application = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == trackedApp.bundleId && !$0.isTerminated }) else {
                continue
            }
            startObservation(for: trackedApp, pid: application.processIdentifier)
        }
    }

    private func startObservation(for trackedApp: TrackedApp, pid: pid_t) {
        accessibilityService.startObserving(bundleId: trackedApp.bundleId, pid: pid) { [weak self] frame in
            self?.handleObservedFrameChange(bundleId: trackedApp.bundleId, frame: frame)
        }
    }

    private func ensureAccessibility() -> Bool {
        refreshPermissions()
        guard accessibilityGranted else {
            statusMessage = "Grant Accessibility access before tracking or restoring windows."
            return false
        }
        return true
    }

    private func ensureSingleMonitor() -> Bool {
        guard NSScreen.screens.count == 1 else {
            statusMessage = "v1 supports one monitor only."
            return false
        }
        return true
    }

    private func lastTrackableApplication() -> NSRunningApplication? {
        if let lastExternalApplication {
            if let matchingPid = NSWorkspace.shared.runningApplications.first(where: {
                $0.processIdentifier == lastExternalApplication.pid && !$0.isTerminated
            }) {
                return matchingPid
            }

            if let matchingBundle = NSWorkspace.shared.runningApplications.first(where: {
                $0.bundleIdentifier == lastExternalApplication.bundleId && !$0.isTerminated
            }) {
                return matchingBundle
            }
        }

        if let frontmost = NSWorkspace.shared.frontmostApplication,
           let bundleId = frontmost.bundleIdentifier,
           bundleId != Bundle.main.bundleIdentifier {
            lastExternalApplication = LastActiveApp(
                bundleId: bundleId,
                pid: frontmost.processIdentifier
            )
            return frontmost
        }

        return nil
    }

    private func currentDisplayFingerprint() -> DisplayFingerprint {
        let visibleFrame = NSScreen.main?.visibleFrame ?? .zero
        return DisplayFingerprint(
            width: visibleFrame.width,
            height: visibleFrame.height,
            originX: visibleFrame.origin.x,
            originY: visibleFrame.origin.y
        )
    }

    private func refreshLaunchAtLoginState() {
        if #available(macOS 13.0, *) {
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
        }
    }

    private func upsertTrackedApp(_ trackedApp: TrackedApp) {
        if let index = trackedApps.firstIndex(where: { $0.bundleId == trackedApp.bundleId }) {
            trackedApps[index] = trackedApp
        } else {
            trackedApps.append(trackedApp)
        }

        trackedApps.sort(by: Self.sortTrackedApps)
        persist()
    }

    private func persist() {
        let state = PersistedState(
            trackedApps: trackedApps,
            appState: AppState(
                trackingPaused: trackingPaused,
                launchAtLoginEnabled: launchAtLoginEnabled
            )
        )
        persistenceStore.save(state)
    }

    private func scheduleSuppressionReset(for bundleId: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            self?.suppressedBundles.remove(bundleId)
        }
    }

    private static func sortTrackedApps(lhs: TrackedApp, rhs: TrackedApp) -> Bool {
        lhs.appName.localizedCaseInsensitiveCompare(rhs.appName) == .orderedAscending
    }
}
