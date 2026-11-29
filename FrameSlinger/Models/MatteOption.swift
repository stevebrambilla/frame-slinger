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
        case panoramic

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .none: return "None"
            case .modernThin: return "Thin"
            case .modern: return "Modern"
            case .modernWide: return "Wide"
            case .shadowbox: return "Shadowbox"
            case .flexible: return "Flexible"
            case .panoramic: return "Panoramic"
            }
        }

        /// True when the TV adapts the matte opening to preserve the source image's own aspect ratio.
        var preservesOriginalAspectRatio: Bool {
            self == .flexible
        }
    }

    enum ColorOption: String, CaseIterable, Identifiable, Codable, Sendable {
        // Neutrals
        case polar
        case warm
        case antique
        case neutral
        case sand
        case black
        // Warm / Earth
        case terracotta
        case apricot
        case burgundy
        case sandpink
        case pastelpink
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
            case .terracotta: return "Terracotta"
            case .apricot: return "Apricot"
            case .burgundy: return "Burgundy"
            case .sandpink: return "Sand Pink"
            case .pastelpink: return "Pastel Pink"
            case .sage: return "Sage"
            case .seafoam: return "Seafoam"
            case .turquoise: return "Turquoise"
            case .skyblue: return "Sky Blue"
            case .navy: return "Navy"
            }
        }

        var rgb: (r: Double, g: Double, b: Double) {
            switch self {
            case .polar:      return (0.953, 0.953, 0.945)
            case .warm:       return (0.933, 0.914, 0.875)
            case .antique:    return (0.875, 0.835, 0.765)
            case .neutral:    return (0.820, 0.816, 0.804)
            case .sand:       return (0.788, 0.729, 0.647)
            case .black:      return (0.125, 0.129, 0.137)
            case .terracotta: return (0.722, 0.412, 0.329)
            case .apricot:    return (0.882, 0.675, 0.525)
            case .burgundy:   return (0.420, 0.176, 0.212)
            case .sandpink:   return (0.843, 0.729, 0.706)
            case .pastelpink: return (0.914, 0.800, 0.824)
            case .sage:       return (0.612, 0.663, 0.592)
            case .seafoam:    return (0.686, 0.776, 0.753)
            case .turquoise:  return (0.282, 0.557, 0.588)
            case .skyblue:    return (0.616, 0.753, 0.843)
            case .navy:       return (0.165, 0.220, 0.322)
            }
        }

        var swiftUIColor: Color {
            let c = rgb
            return Color(red: c.r, green: c.g, blue: c.b)
        }

        var isDark: Bool {
            let c = rgb
            let luminance = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
            return luminance < 0.42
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

    /// Normalizes firmware quirks (e.g. some Samsung models spell `burgundy` as `burgandy`).
    func samsungMatteID(supportedColorIDs: [String]?) -> String {
        guard style != .none else { return "none" }
        var colorID = resolvedColor.rawValue
        if resolvedColor == .burgundy,
           let supportedColorIDs,
           !supportedColorIDs.contains("burgundy"),
           supportedColorIDs.contains("burgandy") {
            colorID = "burgandy"
        }
        return "\(style.rawValue)_\(colorID)"
    }
}
