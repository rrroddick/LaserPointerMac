import SwiftUI

@main
struct LaserPointerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject private var appState = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu()
        } label: {
            Image(nsImage: appState.isLaserActive ? MenuBarIcon.on : MenuBarIcon.off)
        }

        Settings {
            SettingsView()
                .environmentObject(SettingsStore.shared)
        }
    }
}

struct MenuBarMenu: View {
    @ObservedObject var appState = AppState.shared
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(appState.isLaserActive ? "Disable Laser" : "Enable Laser") {
            AppState.shared.toggleLaser()
        }

        if appState.isLaserActive {
            Text("● Laser Active")
        } else {
            Text("○ Laser Inactive")
        }

        Divider()

        Button("Settings…") {
            openSettings()
            NSApp.activate(ignoringOtherApps: true)
        }

        Divider()

        Button("Quit LaserPointer") {
            NSApplication.shared.terminate(nil)
        }
    }
}
