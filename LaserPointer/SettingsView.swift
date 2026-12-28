import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        TabView {
            LaserSettingsTab()
                .environmentObject(settings)
                .tabItem {
                    Label("Laser", systemImage: "light.max")
                }

            ArrowSettingsTab()
                .environmentObject(settings)
                .tabItem {
                    Label("Arrow", systemImage: "arrow.right")
                }

            FreehandSettingsTab()
                .environmentObject(settings)
                .tabItem {
                    Label("Freehand", systemImage: "scribble")
                }

            ShortcutsSettingsTab()
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }
        }
        .frame(width: 480, height: 600)
        .onAppear {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

// MARK: - Laser Settings Tab

struct LaserSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var selectedColor: Color = .red

    var body: some View {
        Form {
            Section {
                OverlayPreview(subject: .laser).frame(height: 120)
                HStack {
                    ForEach(LaserPreset.all) { preset in
                        Button { preset.apply(settings) } label: {
                            Text(preset.name).frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            Section("Laser Type") {
                Picker("Type", selection: $settings.laserType) {
                    ForEach(LaserType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Appearance") {
                HStack {
                    Text("Color")
                    Spacer()
                    ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                        .labelsHidden()
                        .onChange(of: selectedColor) { _, newValue in
                            settings.laserColor = newValue
                        }
                        .onChange(of: settings.laserColorHex) { _, newHex in
                            // Changed by a preset rather than by this picker.
                            if selectedColor.toHex() != newHex { selectedColor = settings.laserColor }
                        }
                }

                if settings.laserType == .spotlight {
                    LabeledSlider(label: "Size", value: $settings.spotlightSize, range: 100...800, format: "%.0f pt")
                    LabeledSlider(label: "Darkness", value: $settings.spotlightDim, range: 0.2...0.95, format: "%.0f%%", multiplier: 100)
                } else {
                    LabeledSlider(label: "Size", value: $settings.laserSize, range: 10...200, format: "%.0f pt")
                    LabeledSlider(label: "Opacity", value: $settings.laserOpacity, range: 0.1...1.0, format: "%.0f%%", multiplier: 100)
                }

                if settings.laserType == .ring {
                    LabeledSlider(label: "Border Width", value: $settings.laserBorderWidth, range: 1...20, format: "%.1f pt")
                }
                if settings.laserType == .glow {
                    Toggle("HDR brightness on supported displays", isOn: $settings.laserHDREnabled)
                }
            }

            Section("Animation") {
                Toggle("Click ripple", isOn: $settings.clickRippleEnabled)
                if settings.laserType != .spotlight {
                    Toggle("Enable pulse animation", isOn: $settings.laserAnimationEnabled)
                    Toggle("Comet trail", isOn: $settings.laserTrailEnabled)
                    if settings.laserTrailEnabled {
                        LabeledSlider(label: "Trail Duration", value: $settings.laserTrailDuration, range: 0.1...1.0, format: "%.2f s")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            selectedColor = settings.laserColor
        }
    }
}

// MARK: - Arrow Settings Tab

struct ArrowSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var selectedColor: Color = .blue

    var body: some View {
        Form {
            Section {
                OverlayPreview(subject: .arrow).frame(height: 120)
            }

            Section("Arrow Appearance") {
                HStack {
                    Text("Color")
                    Spacer()
                    ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                        .labelsHidden()
                        .onChange(of: selectedColor) { _, newValue in
                            settings.arrowColor = newValue
                        }
                        .onChange(of: settings.arrowColorHex) { _, newHex in
                            if selectedColor.toHex() != newHex { selectedColor = settings.arrowColor }
                        }
                }

                LabeledSlider(label: "Line Width", value: $settings.arrowLineWidth, range: 1...20, format: "%.1f pt")
                LabeledSlider(label: "Head Size", value: $settings.arrowHeadSize, range: 8...60, format: "%.0f pt")
                Toggle("Contrast outline", isOn: $settings.arrowOutlineEnabled)
            }

            Section("Usage") {
                Text("While the laser is active, hold Ctrl (or your custom shortcut) to draw a temporary arrow from the starting mouse position to the current position.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            selectedColor = settings.arrowColor
        }
    }
}

// MARK: - Freehand Settings Tab

struct FreehandSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var selectedColor: Color = .blue

    var body: some View {
        Form {
            Section {
                OverlayPreview(subject: .freehand).frame(height: 120)
            }

            Section("Freehand Appearance") {
                HStack {
                    Text("Color")
                    Spacer()
                    ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                        .labelsHidden()
                        .onChange(of: selectedColor) { _, newValue in
                            settings.freehandColor = newValue
                        }
                        .onChange(of: settings.freehandColorHex) { _, newHex in
                            if selectedColor.toHex() != newHex { selectedColor = settings.freehandColor }
                        }
                }

                LabeledSlider(label: "Line Width", value: $settings.freehandLineWidth, range: 1...20, format: "%.1f pt")
                LabeledSlider(label: "Opacity", value: $settings.freehandOpacity, range: 0.1...1.0, format: "%.0f%%", multiplier: 100)
                Toggle("Neon glow", isOn: $settings.freehandGlowEnabled)
            }

            Section("Fade Out") {
                LabeledSlider(label: "Fade Duration", value: $settings.freehandFadeDuration, range: 0.3...5.0, format: "%.1f s")
            }

            Section("Usage") {
                Text("While the laser is active, hold Option to draw freely on screen. The drawing dissolves when you release the key. With a custom shortcut you can draw even when the laser is off.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            selectedColor = settings.freehandColor
        }
    }
}

// MARK: - Shortcuts Settings Tab

struct ShortcutsSettingsTab: View {
    @State private var isConfirmingReset = false

    var body: some View {
        Form {
            Section("Global Shortcuts") {
                HStack {
                    Text("Toggle Laser")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .toggleLaser)
                }

                HStack {
                    Text("Draw Arrow (hold)")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .drawArrow)
                }

                HStack {
                    Text("Draw Freehand (hold)")
                    Spacer()
                    KeyboardShortcuts.Recorder("", name: .drawFreehand)
                }
            }

            Section("Info") {
                Text("The \"Toggle Laser\" shortcut turns the laser overlay on/off.\n\nThe \"Draw Arrow\" shortcut draws a temporary arrow while held down. It only works when the laser is active.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset All Settings…", role: .destructive) { isConfirmingReset = true }
                    .confirmationDialog("Reset all settings?", isPresented: $isConfirmingReset) {
                        Button("Reset", role: .destructive) { SettingsStore.shared.resetAll() }
                    } message: {
                        Text("Laser, arrow, freehand and shortcuts go back to their defaults. The welcome window will appear at the next launch.")
                    }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Reusable Slider

struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: String = "%.1f"
    var multiplier: Double = 1

    var body: some View {
        HStack {
            Text(label)
            Slider(value: $value, in: range)
            Text(String(format: format, value * multiplier))
                .monospacedDigit()
                .frame(width: 60, alignment: .trailing)
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(SettingsStore.shared)
}
