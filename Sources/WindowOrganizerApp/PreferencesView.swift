import SwiftUI

struct PreferencesView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Startup") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Window Organizer is running in the menu bar.")
                        .font(.headline)
                    Text("Use the menu bar icon to track the current app and restore saved window positions.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("Permissions") {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.accessibilityStatusText)
                    HStack {
                        Button("Check Again") {
                            model.refreshPermissions()
                        }
                        Button("Open Accessibility Settings") {
                            model.openAccessibilitySettings()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("Launch at Login") {
                Toggle("Launch Window Organizer when I log in", isOn: Binding(
                    get: { model.launchAtLoginEnabled },
                    set: { model.setLaunchAtLogin(enabled: $0) }
                ))
            }

            GroupBox("Tracked Apps") {
                if model.trackedApps.isEmpty {
                    Text("No apps are being tracked yet.")
                        .foregroundStyle(.secondary)
                } else {
                    List {
                        ForEach(model.trackedApps) { trackedApp in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(trackedApp.appName)
                                    Text(trackedApp.bundleId)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Untrack") {
                                    model.untrack(trackedApp)
                                }
                            }
                        }
                    }
                    .frame(height: 200)
                }
            }

            Spacer()
        }
        .padding(20)
        .frame(width: 480, height: 420)
    }
}
