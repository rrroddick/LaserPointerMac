import SwiftUI
import KeyboardShortcuts

/// Shown once, on first launch: a menu bar app is otherwise invisible to a new user.
struct WelcomeView: View {
    @ObservedObject private var appState = AppState.shared
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Welcome to LaserPointer").font(.title.bold())
                Text("It lives in the menu bar. Three keys are all you need.")
                    .foregroundStyle(.secondary)
            }

            OverlayPreview(subject: .laser).frame(height: 130)

            VStack(alignment: .leading, spacing: 14) {
                row(KeyboardShortcuts.getShortcut(for: .toggleLaser)?.description ?? "Menu bar",
                    "Turn the laser on and off", "From any app")
                row("⌃ Control", "Hold to draw an arrow", "While the laser is on")
                row("⌥ Option", "Hold to draw freehand", "While the laser is on")
            }

            HStack {
                Button("Close", action: onClose)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(appState.isLaserActive ? "Turn Off Laser" : "Try the Laser") { appState.toggleLaser() }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 440)
    }

    private func row(_ key: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Text(key)
                .font(.system(.body, design: .rounded).weight(.semibold))
                .frame(width: 96, height: 32)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
