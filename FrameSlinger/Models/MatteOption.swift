import Foundation
import SwiftUI

/// Represents a Samsung Frame TV Art Mode matte configuration (`{style}_{color}` or `"none"`).
struct MatteOption: Equatable, Hashable, Codable, Sendable {
    enum Style: String, CaseIterable, Identifiable, Codable, Sendable {
        case none
        case modernThin = "modernthin"
        case modern
        case modernWide = "modernwide"
        case shadowbox
        case flexible

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .none: return "None"
            case .modernThin: return "Thin"
            case .modern: return "Modern"
            case .modernWide: return "Wide"
            case .shadowbox: return "Shadowbox"
            case .flexible: return "Flexible"
            }
        }

        /// True when the TV adapts the matte opening to preserve the source image's own aspect ratio.
        var preservesOriginalAspectRatio: Bool {
            self == .flexible
        }
    }

    /// All 16 official Samsung Frame TV matte colors with exact firmware wire IDs and RGB values from `get_matte_list`.
    enum ColorOption: String, CaseIterable, Identifiable, Codable, Sendable {
        // Neutrals
        case polar
        case warm
        case antique
        case neutral
        case sand
        case black
        // Warm / Purples
        case apricot
        case redorange
        case burgandy
        case byzantine
        case lavender
        // Cool / Greens & Blues
        case sage
        case seafoam
        case turquoise
        case skyblue
        case navy

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .polar: return "Polar"
            case .warm: return "Warm"
            case .antique: return "Antique"
            case .neutral: return "Neutral"
            case .sand: return "Sand"
            case .black: return "Black"
            case .apricot: return "Apricot"
            case .redorange: return "Terracotta"
            case .burgandy: return "Burgundy"
            case .byzantine: return "Byzantine"
            case .lavender: return "Lavender"
            case .sage: return "Sage"
            case .seafoam: return "Seafoam"
            case .turquoise: return "Turquoise"
            case .skyblue: return "Sky Blue"
            case .navy: return "Navy"
            }
        }

        /// Calibrated 0–255 sRGB preview swatches based on Samsung `get_matte_list` values,
        /// tuned to match how The Frame's matte anti-glare panel renders paper tones in Art Mode.
        var rgb255: (r: Double, g: Double, b: Double) {
            switch self {
            case .polar:      return (232, 230, 231)
            case .warm:       return (231, 231, 223)
            case .antique:    return (224, 219, 210)
            case .neutral:    return (137, 136, 134)
            case .sand:       return (198, 190, 174)
            case .black:      return (34, 34, 33)
            case .apricot:    return (239, 188, 96)
            case .redorange:  return (219, 103, 66)
            case .burgandy:   return (98, 39, 46)
            case .byzantine:  return (136, 86, 137)
            case .lavender:   return (182, 171, 177)
            case .sage:       return (184, 187, 173)
            case .seafoam:    return (132, 139, 138)
            case .turquoise:  return (46, 150, 141)
            case .skyblue:    return (105, 192, 211)
            case .navy:       return (58, 64, 73)
            }
        }

        var swiftUIColor: Color {
            let c = rgb255
            return Color(red: c.r / 255.0, green: c.g / 255.0, blue: c.b / 255.0)
        }

        var isDark: Bool {
            let c = rgb255
            let luminance = (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) / 255.0
            return luminance < 0.45
        }
    }

    var style: Style
    var color: ColorOption?

    static let none = MatteOption(style: .none, color: nil)

    var resolvedColor: ColorOption {
        color ?? .polar
    }

    var isEnabled: Bool {
        style != .none
    }

    var buttonSummary: String {
        guard isEnabled else { return "Matte" }
        return "\(style.displayName) · \(resolvedColor.displayName)"
    }

    /// Serialized Samsung Art Mode `matte_id` / `portrait_matte_id` value.
    var samsungMatteID: String {
        samsungMatteID(supportedColorIDs: nil)
    }

    /// Normalizes firmware spelling variants if `get_matte_list` reports a different spelling.
    func samsungMatteID(supportedColorIDs: [String]?) -> String {
        guard style != .none else { return "none" }
        return "\(style.rawValue)_\(resolvedColorID(supportedColorIDs: supportedColorIDs))"
    }

    /// Samsung Frame TVs reject landscape-only styles (`modernwide`) in `portrait_matte_id`
    /// with error `-1` / `-7`. Fall back to `shadowbox_<color>` for portrait orientation.
    func samsungPortraitMatteID(supportedColorIDs: [String]?) -> String {
        guard style != .none else { return "none" }
        let colorID = resolvedColorID(supportedColorIDs: supportedColorIDs)
        switch style {
        case .modernWide:
            return "shadowbox_\(colorID)"
        default:
            return "\(style.rawValue)_\(colorID)"
        }
    }

    private func resolvedColorID(supportedColorIDs: [String]?) -> String {
        var colorID = resolvedColor.rawValue
        if let supportedColorIDs, !supportedColorIDs.contains(colorID) {
            switch resolvedColor {
            case .burgandy where supportedColorIDs.contains("burgundy"):
                colorID = "burgundy"
            case .redorange where supportedColorIDs.contains("terracotta"):
                colorID = "terracotta"
            default:
                break
            }
        }
        return colorID
    }
}
