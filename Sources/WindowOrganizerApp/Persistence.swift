import Foundation
import AppKit

final class PersistenceStore {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> PersistedState {
        guard let data = try? Data(contentsOf: fileURL) else {
            return PersistedState()
        }

        do {
            return try decoder.decode(PersistedState.self, from: data)
        } catch {
            NSLog("WindowOrganizer failed to decode persisted state: \(error.localizedDescription)")
            return PersistedState()
        }
    }

    func save(_ state: PersistedState) {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("WindowOrganizer failed to save state: \(error.localizedDescription)")
        }
    }

    private static func defaultFileURL() -> URL {
        let baseDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return baseDirectory
            .appendingPathComponent("WindowOrganizer", isDirectory: true)
            .appendingPathComponent("state.json")
    }
}
