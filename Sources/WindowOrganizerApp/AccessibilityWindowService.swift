import AppKit
import ApplicationServices
import Foundation

struct RunningAppContext {
    let bundleId: String
    let appName: String
    let pid: pid_t
    let frame: CGRect
}

final class AccessibilityWindowService {
    typealias FrameChangeHandler = @MainActor (CGRect) -> Void

    private final class Observation {
        let bundleId: String
        let pid: pid_t
        let observer: AXObserver
        let appElement: AXUIElement
        let frameChangeHandler: FrameChangeHandler
        var observedWindow: AXUIElement?

        init(bundleId: String, pid: pid_t, observer: AXObserver, appElement: AXUIElement, frameChangeHandler: @escaping FrameChangeHandler) {
            self.bundleId = bundleId
            self.pid = pid
            self.observer = observer
            self.appElement = appElement
            self.frameChangeHandler = frameChangeHandler
        }
    }

    private var observations: [String: Observation] = [:]

    func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func context(for application: NSRunningApplication) -> RunningAppContext? {
        guard let bundleId = application.bundleIdentifier,
              let frame = frameForMainWindow(of: application.processIdentifier)
        else {
            return nil
        }

        return RunningAppContext(
            bundleId: bundleId,
            appName: application.localizedName ?? bundleId,
            pid: application.processIdentifier,
            frame: frame
        )
    }

    func frameForMainWindow(of pid: pid_t) -> CGRect? {
        let appElement = AXUIElementCreateApplication(pid)
        guard let window = copyFocusedOrMainWindow(from: appElement) else {
            return nil
        }
        return frame(of: window)
    }

    func setFrame(_ frame: CGRect, forBundleId bundleId: String) -> Bool {
        guard let application = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId && !$0.isTerminated }) else {
            return false
        }

        let appElement = AXUIElementCreateApplication(application.processIdentifier)
        guard let window = copyFocusedOrMainWindow(from: appElement) else {
            return false
        }

        let position = CGPoint(x: frame.origin.x, y: frame.origin.y)
        let size = CGSize(width: frame.size.width, height: frame.size.height)

        var mutablePosition = position
        var mutableSize = size
        guard let positionValue = AXValueCreate(.cgPoint, &mutablePosition),
              let sizeValue = AXValueCreate(.cgSize, &mutableSize) else {
            return false
        }

        let setPosition = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, positionValue)
        let setSize = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        return setPosition == .success && setSize == .success
    }

    func startObserving(bundleId: String, pid: pid_t, onFrameChange: @escaping FrameChangeHandler) {
        if let observation = observations[bundleId], observation.pid == pid {
            refreshObservedWindow(for: observation)
            return
        }

        stopObserving(bundleId: bundleId)

        var observer: AXObserver?
        let callback: AXObserverCallback = { observerRef, _, notification, refcon in
            guard let refcon else { return }
            let service = Unmanaged<AccessibilityWindowService>.fromOpaque(refcon).takeUnretainedValue()
            service.handleNotification(observer: observerRef, notification: notification as String)
        }

        let result = AXObserverCreate(pid, callback, &observer)
        guard result == .success, let observer else {
            NSLog("WindowOrganizer failed to create AXObserver for \(bundleId)")
            return
        }

        let appElement = AXUIElementCreateApplication(pid)
        let observation = Observation(
            bundleId: bundleId,
            pid: pid,
            observer: observer,
            appElement: appElement,
            frameChangeHandler: onFrameChange
        )
        observations[bundleId] = observation

        AXObserverAddNotification(observer, appElement, kAXFocusedWindowChangedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        refreshObservedWindow(for: observation)
    }

    func stopObserving(bundleId: String) {
        guard let observation = observations.removeValue(forKey: bundleId) else {
            return
        }

        if let observedWindow = observation.observedWindow {
            AXObserverRemoveNotification(observation.observer, observedWindow, kAXMovedNotification as CFString)
            AXObserverRemoveNotification(observation.observer, observedWindow, kAXResizedNotification as CFString)
        }

        AXObserverRemoveNotification(observation.observer, observation.appElement, kAXFocusedWindowChangedNotification as CFString)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observation.observer), .defaultMode)
    }

    func stopAllObserving() {
        for bundleId in observations.keys {
            stopObserving(bundleId: bundleId)
        }
    }

    private func handleNotification(observer: AXObserver, notification: String) {
        guard let observation = observations.values.first(where: { $0.observer == observer }) else {
            return
        }

        if notification == (kAXFocusedWindowChangedNotification as String) {
            refreshObservedWindow(for: observation)
        } else if notification == (kAXMovedNotification as String) || notification == (kAXResizedNotification as String) {
            guard let window = observation.observedWindow,
                  let newFrame = frame(of: window)
            else {
                return
            }

            Task { @MainActor in
                observation.frameChangeHandler(newFrame)
            }
        }
    }

    private func refreshObservedWindow(for observation: Observation) {
        let newWindow = copyFocusedOrMainWindow(from: observation.appElement)

        if let oldWindow = observation.observedWindow {
            AXObserverRemoveNotification(observation.observer, oldWindow, kAXMovedNotification as CFString)
            AXObserverRemoveNotification(observation.observer, oldWindow, kAXResizedNotification as CFString)
        }

        observation.observedWindow = newWindow

        guard let newWindow else {
            return
        }

        AXObserverAddNotification(observation.observer, newWindow, kAXMovedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
        AXObserverAddNotification(observation.observer, newWindow, kAXResizedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
    }

    private func copyFocusedOrMainWindow(from appElement: AXUIElement) -> AXUIElement? {
        if let focusedWindow = copyElementAttribute(named: kAXFocusedWindowAttribute as CFString, from: appElement) {
            return focusedWindow
        }

        return copyElementAttribute(named: kAXMainWindowAttribute as CFString, from: appElement)
    }

    private func frame(of window: AXUIElement) -> CGRect? {
        guard let positionValue = copyAXValueAttribute(named: kAXPositionAttribute as CFString, from: window),
              let sizeValue = copyAXValueAttribute(named: kAXSizeAttribute as CFString, from: window)
        else {
            return nil
        }

        var position = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(positionValue, .cgPoint, &position)
        AXValueGetValue(sizeValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }

    private func copyElementAttribute(named attribute: CFString, from element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else {
            return nil
        }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private func copyAXValueAttribute(named attribute: CFString, from element: AXUIElement) -> AXValue? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard result == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID()
        else {
            return nil
        }
        return unsafeBitCast(value, to: AXValue.self)
    }
}
