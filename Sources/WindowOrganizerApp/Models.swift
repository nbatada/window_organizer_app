import Foundation
import CoreGraphics

struct WindowFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(rect: CGRect) {
        self.x = rect.origin.x
        self.y = rect.origin.y
        self.width = rect.size.width
        self.height = rect.size.height
    }

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

struct DisplayFingerprint: Codable, Equatable {
    var width: Double
    var height: Double
    var originX: Double
    var originY: Double
}

struct TrackedApp: Codable, Equatable, Identifiable {
    var bundleId: String
    var appName: String
    var displayFingerprint: DisplayFingerprint
    var frame: WindowFrame
    var trackingEnabled: Bool
    var lastUpdatedAt: Date

    var id: String { bundleId }
}

struct AppState: Codable, Equatable {
    var trackingPaused: Bool = false
    var launchAtLoginEnabled: Bool = false
}

struct PersistedState: Codable, Equatable {
    var trackedApps: [TrackedApp] = []
    var appState: AppState = AppState()
}

enum FrameClamp {
    static func clamp(_ rect: CGRect, to visibleFrame: CGRect) -> CGRect {
        guard visibleFrame.width > 0, visibleFrame.height > 0 else {
            return rect
        }

        let width = min(max(rect.width, 80), visibleFrame.width)
        let height = min(max(rect.height, 80), visibleFrame.height)

        let minX = visibleFrame.minX
        let maxX = visibleFrame.maxX - width
        let minY = visibleFrame.minY
        let maxY = visibleFrame.maxY - height

        let x = min(max(rect.minX, minX), maxX)
        let y = min(max(rect.minY, minY), maxY)

        return CGRect(x: x, y: y, width: width, height: height)
    }
}
