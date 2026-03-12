import SwiftUI

@main
struct WindowOrganizerApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("Window Organizer", systemImage: "macwindow.on.rectangle") {
            Section {
                Text(model.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Actions") {
                Button("Track Current App") {
                    model.trackCurrentApp()
                }

                Button("Restore Tracked Windows") {
                    model.restoreTrackedWindows()
                }
                .disabled(model.trackedApps.isEmpty)

                Toggle("Pause Tracking", isOn: Binding(
                    get: { model.trackingPaused },
                    set: { _ in model.togglePauseTracking() }
                ))
            }

            Section("Tracked Apps") {
                if model.trackedApps.isEmpty {
                    Text("No tracked apps")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.trackedApps) { trackedApp in
                        Button("Untrack \(trackedApp.appName)") {
                            model.untrack(trackedApp)
                        }
                    }
                }
            }

            Section("Permissions") {
                Button("Enable Accessibility Access") {
                    model.requestAccessibilityPermission()
                }
                Button("Open Accessibility Settings") {
                    model.openAccessibilitySettings()
                }
            }

            Section {
                Button("Preferences…") {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }
                Divider()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }

        Settings {
            PreferencesView(model: model)
        }
    }
}
