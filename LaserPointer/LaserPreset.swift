import Foundation

/// One-click looks. They only set laser options; arrow, freehand and shortcuts are untouched.
struct LaserPreset: Identifiable {
    let name: String
    let apply: (SettingsStore) -> Void
    var id: String { name }

    static let all: [LaserPreset] = [
        // Same look as the defaults in SettingsStore.
        LaserPreset(name: "Neon") {
            $0.laserType = .glow
            $0.laserColorHex = "#00F0A8"
            $0.laserSize = 46
            $0.laserOpacity = 1
            $0.laserAnimationEnabled = true
            $0.laserTrailEnabled = true
            $0.laserTrailDuration = 0.35
        },
        LaserPreset(name: "Classic") {
            $0.laserType = .dot
            $0.laserColorHex = "#FF3B30"
            $0.laserSize = 18
            $0.laserOpacity = 0.9
            $0.laserAnimationEnabled = false
            $0.laserTrailEnabled = false
        },
        LaserPreset(name: "Laser") {
            $0.laserType = .glow
            $0.laserColorHex = "#FF3B30"
            $0.laserSize = 40
            $0.laserOpacity = 0.8
            $0.laserAnimationEnabled = true
            $0.laserTrailEnabled = true
            $0.laserTrailDuration = 0.35
        },
        LaserPreset(name: "Comet") {
            $0.laserType = .glow
            $0.laserColorHex = "#2E9BFF"
            $0.laserSize = 48
            $0.laserOpacity = 1
            $0.laserAnimationEnabled = false
            $0.laserTrailEnabled = true
            $0.laserTrailDuration = 0.8
        },
        LaserPreset(name: "Spotlight") {
            $0.laserType = .spotlight
            $0.spotlightSize = 260
            $0.spotlightDim = 0.6
        },
    ]
}
