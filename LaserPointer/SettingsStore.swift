import SwiftUI
import Combine

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    // MARK: - Laser Settings

    @AppStorage("laserType") var laserType: LaserType = .glow
    @AppStorage("laserSize") var laserSize: Double = 40
    @AppStorage("laserOpacity") var laserOpacity: Double = 0.8
    @AppStorage("laserBorderWidth") var laserBorderWidth: Double = 3
    @AppStorage("laserAnimationEnabled") var laserAnimationEnabled: Bool = true

    @AppStorage("laserHDREnabled") var laserHDREnabled: Bool = true
    @AppStorage("laserTrailEnabled") var laserTrailEnabled: Bool = true
    @AppStorage("laserTrailDuration") var laserTrailDuration: Double = 0.35

    @AppStorage("spotlightSize") var spotlightSize: Double = 260
    @AppStorage("spotlightDim") var spotlightDim: Double = 0.6
    @AppStorage("clickRippleEnabled") var clickRippleEnabled: Bool = true

    // Color stored as hex string
    @AppStorage("laserColorHex") var laserColorHex: String = "#FF3B30"

    var laserColor: Color {
        get { Color(hex: laserColorHex) ?? .red }
        set { laserColorHex = newValue.toHex() ?? "#FF3B30" }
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

    @AppStorage("arrowColorHex") var arrowColorHex: String = "#007AFF"
    @AppStorage("arrowLineWidth") var arrowLineWidth: Double = 3
    @AppStorage("arrowHeadSize") var arrowHeadSize: Double = 16
    @AppStorage("arrowOutlineEnabled") var arrowOutlineEnabled: Bool = true

    var arrowColor: Color {
        get { Color(hex: arrowColorHex) ?? .blue }
        set { arrowColorHex = newValue.toHex() ?? "#007AFF" }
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

    @AppStorage("freehandColorHex") var freehandColorHex: String = "#007AFF"
    @AppStorage("freehandLineWidth") var freehandLineWidth: Double = 3
    @AppStorage("freehandOpacity") var freehandOpacity: Double = 1.0
    @AppStorage("freehandFadeDuration") var freehandFadeDuration: Double = 1.0
    @AppStorage("freehandGlowEnabled") var freehandGlowEnabled: Bool = true

    var freehandColor: Color {
        get { Color(hex: freehandColorHex) ?? .blue }
        set { freehandColorHex = newValue.toHex() ?? "#007AFF" }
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
