import SwiftUI
import Combine
import KeyboardShortcuts

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    /// What a new user gets. Also used by `resetAll`.
    enum Default {
        static let laserType: LaserType = .glow
        static let laserSize: Double = 46
        static let laserOpacity: Double = 1
        static let laserBorderWidth: Double = 3
        static let laserAnimationEnabled: Bool = true
        static let laserHDREnabled: Bool = true
        static let laserTrailEnabled: Bool = true
        static let laserTrailDuration: Double = 0.35
        static let spotlightSize: Double = 260
        static let spotlightDim: Double = 0.6
        static let clickRippleEnabled: Bool = true
        static let laserColorHex: String = "#00F0A8"
        static let arrowColorHex: String = "#FF2E88"
        static let arrowLineWidth: Double = 5
        static let arrowHeadSize: Double = 24
        static let arrowOutlineEnabled: Bool = true
        static let freehandColorHex: String = "#FF2E88"
        static let freehandLineWidth: Double = 4
        static let freehandOpacity: Double = 1.0
        static let freehandFadeDuration: Double = 1.5
        static let freehandGlowEnabled: Bool = true
    }

    // MARK: - Laser Settings

    @AppStorage("laserType") var laserType: LaserType = Default.laserType
    @AppStorage("laserSize") var laserSize: Double = Default.laserSize
    @AppStorage("laserOpacity") var laserOpacity: Double = Default.laserOpacity
    @AppStorage("laserBorderWidth") var laserBorderWidth: Double = Default.laserBorderWidth
    @AppStorage("laserAnimationEnabled") var laserAnimationEnabled: Bool = Default.laserAnimationEnabled

    @AppStorage("laserHDREnabled") var laserHDREnabled: Bool = Default.laserHDREnabled
    @AppStorage("laserTrailEnabled") var laserTrailEnabled: Bool = Default.laserTrailEnabled
    @AppStorage("laserTrailDuration") var laserTrailDuration: Double = Default.laserTrailDuration

    @AppStorage("spotlightSize") var spotlightSize: Double = Default.spotlightSize
    @AppStorage("spotlightDim") var spotlightDim: Double = Default.spotlightDim
    @AppStorage("clickRippleEnabled") var clickRippleEnabled: Bool = Default.clickRippleEnabled

    // Color stored as hex string
    @AppStorage("laserColorHex") var laserColorHex: String = Default.laserColorHex

    var laserColor: Color {
        get { Color(hex: laserColorHex) ?? .green }
        set { laserColorHex = newValue.toHex() ?? Default.laserColorHex }
    }

    private var _laserNSColor: NSColor?
    private var _laserColorHexCached: String = ""
    var laserNSColor: NSColor {
        if _laserNSColor == nil || _laserColorHexCached != laserColorHex {
            _laserColorHexCached = laserColorHex
            _laserNSColor = NSColor(laserColor)
        }
        return _laserNSColor!
    }

    private var _laserDisplayColor: NSColor?
    private var _laserDisplayColorHex: String = ""
    private var _laserDisplayColorOpacity: Double = -1
    /// Laser color with opacity pre-applied. Cached on both hex and opacity so drawLaser
    /// never allocates an NSColor per frame, and correctly invalidates on any setting change.
    var laserDisplayColor: NSColor {
        if _laserDisplayColor == nil
            || _laserDisplayColorHex != laserColorHex
            || _laserDisplayColorOpacity != laserOpacity {
            _laserDisplayColorHex = laserColorHex
            _laserDisplayColorOpacity = laserOpacity
            _laserDisplayColor = laserNSColor.withAlphaComponent(CGFloat(laserOpacity))
        }
        return _laserDisplayColor!
    }

    // MARK: - Arrow Settings

    @AppStorage("arrowColorHex") var arrowColorHex: String = Default.arrowColorHex
    @AppStorage("arrowLineWidth") var arrowLineWidth: Double = Default.arrowLineWidth
    @AppStorage("arrowHeadSize") var arrowHeadSize: Double = Default.arrowHeadSize
    @AppStorage("arrowOutlineEnabled") var arrowOutlineEnabled: Bool = Default.arrowOutlineEnabled

    var arrowColor: Color {
        get { Color(hex: arrowColorHex) ?? .pink }
        set { arrowColorHex = newValue.toHex() ?? Default.arrowColorHex }
    }

    private var _arrowNSColor: NSColor?
    private var _arrowColorHexCached: String = ""
    var arrowNSColor: NSColor {
        if _arrowNSColor == nil || _arrowColorHexCached != arrowColorHex {
            _arrowColorHexCached = arrowColorHex
            _arrowNSColor = NSColor(arrowColor)
        }
        return _arrowNSColor!
    }

    // MARK: - Freehand Draw Settings

    @AppStorage("freehandColorHex") var freehandColorHex: String = Default.freehandColorHex
    @AppStorage("freehandLineWidth") var freehandLineWidth: Double = Default.freehandLineWidth
    @AppStorage("freehandOpacity") var freehandOpacity: Double = Default.freehandOpacity
    @AppStorage("freehandFadeDuration") var freehandFadeDuration: Double = Default.freehandFadeDuration
    @AppStorage("freehandGlowEnabled") var freehandGlowEnabled: Bool = Default.freehandGlowEnabled

    var freehandColor: Color {
        get { Color(hex: freehandColorHex) ?? .pink }
        set { freehandColorHex = newValue.toHex() ?? Default.freehandColorHex }
    }

    private var _freehandNSColor: NSColor?
    private var _freehandColorHexCached: String = ""
    var freehandNSColor: NSColor {
        if _freehandNSColor == nil || _freehandColorHexCached != freehandColorHex {
            _freehandColorHexCached = freehandColorHex
            _freehandNSColor = NSColor(freehandColor)
        }
        return _freehandNSColor!
    }

    private init() {}

    /// Back to a fresh install: every option, the shortcuts, and the welcome window.
    func resetAll() {
        // Assigned explicitly: @AppStorage keeps its old value when a key is just removed.
        laserType = Default.laserType
        laserSize = Default.laserSize
        laserOpacity = Default.laserOpacity
        laserBorderWidth = Default.laserBorderWidth
        laserAnimationEnabled = Default.laserAnimationEnabled
        laserHDREnabled = Default.laserHDREnabled
        laserTrailEnabled = Default.laserTrailEnabled
        laserTrailDuration = Default.laserTrailDuration
        spotlightSize = Default.spotlightSize
        spotlightDim = Default.spotlightDim
        clickRippleEnabled = Default.clickRippleEnabled
        laserColorHex = Default.laserColorHex
        arrowColorHex = Default.arrowColorHex
        arrowLineWidth = Default.arrowLineWidth
        arrowHeadSize = Default.arrowHeadSize
        arrowOutlineEnabled = Default.arrowOutlineEnabled
        freehandColorHex = Default.freehandColorHex
        freehandLineWidth = Default.freehandLineWidth
        freehandOpacity = Default.freehandOpacity
        freehandFadeDuration = Default.freehandFadeDuration
        freehandGlowEnabled = Default.freehandGlowEnabled

        KeyboardShortcuts.reset(.toggleLaser, .drawArrow, .drawFreehand)
        // Then forget them, so future versions can still change the defaults.
        let defaults = UserDefaults.standard
        let stored = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        // KeyboardShortcuts manages its own keys, reset above.
        for key in stored.keys where !key.hasPrefix("KeyboardShortcuts_") { defaults.removeObject(forKey: key) }
    }
}

// MARK: - Laser Type

enum LaserType: String, CaseIterable, Identifiable {
    case dot
    case ring
    case glow
    case spotlight

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dot: return "Dot"
        case .ring: return "Ring"
        case .glow: return "Glow"
        case .spotlight: return "Spotlight"
        }
    }
}

// MARK: - Color Hex Conversion

extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        guard hexSanitized.count == 6 else { return nil }

        var rgbValue: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgbValue)

        let r = Double((rgbValue & 0xFF0000) >> 16) / 255.0
        let g = Double((rgbValue & 0x00FF00) >> 8) / 255.0
        let b = Double(rgbValue & 0x0000FF) / 255.0

        self.init(red: r, green: g, blue: b)
    }

    func toHex() -> String? {
        guard let components = NSColor(self).usingColorSpace(.sRGB)?.cgColor.components else {
            return nil
        }
        let r = Int((min(max(components[safe: 0] ?? 0, 0), 1) * 255).rounded())
        let g = Int((min(max(components[safe: 1] ?? 0, 0), 1) * 255).rounded())
        let b = Int((min(max(components[safe: 2] ?? 0, 0), 1) * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
