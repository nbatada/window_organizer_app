import XCTest
@testable import WindowOrganizerApp

final class WindowOrganizerAppTests: XCTestCase {
    func testFrameClampKeepsWindowInsideVisibleFrame() {
        let visibleFrame = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let frame = CGRect(x: -50, y: 780, width: 1400, height: 200)

        let clamped = FrameClamp.clamp(frame, to: visibleFrame)

        XCTAssertEqual(clamped.origin.x, 0)
        XCTAssertEqual(clamped.origin.y, 600)
        XCTAssertEqual(clamped.width, 1200)
        XCTAssertEqual(clamped.height, 200)
    }

    func testPersistenceStoreRoundTripsTrackedApps() throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = PersistenceStore(fileURL: tempDirectory.appendingPathComponent("state.json"))
        let persistedState = PersistedState(
            trackedApps: [
                TrackedApp(
                    bundleId: "com.apple.Terminal",
                    appName: "Terminal",
                    displayFingerprint: DisplayFingerprint(width: 1440, height: 900, originX: 0, originY: 0),
                    frame: WindowFrame(rect: CGRect(x: 10, y: 20, width: 700, height: 500)),
                    trackingEnabled: true,
                    lastUpdatedAt: Date(timeIntervalSince1970: 1_700_000_000)
                )
            ],
            appState: AppState(trackingPaused: true, launchAtLoginEnabled: false)
        )

        store.save(persistedState)

        let reloadedState = store.load()
        XCTAssertEqual(reloadedState, persistedState)
    }
}
