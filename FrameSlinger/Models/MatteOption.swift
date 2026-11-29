import Foundation

/// Represents a Samsung Frame TV matte configuration.
/// v1 always sends `.none`, while keeping the model and protocol layers ready for a future matte picker UI.
struct MatteOption: Equatable, Hashable, Codable, Sendable {
    enum Style: String, CaseIterable, Codable, Sendable {
        case none
        case modern
        case modernThin = "modernthin"
        case modernWide = "modernwide"
        case flexible
        case shadowbox
        case panoramic
    }

    enum ColorOption: String, CaseIterable, Codable, Sendable {
        case polar
        case warm
        case antique
        case neutral
        case sand
        case terracotta
        case apricot
        case navy
        case burgundy
        case black
        case sage
        case seafoam
    }

    var style: Style
    var color: ColorOption?

    static let none = MatteOption(style: .none, color: nil)

    /// Serialized Samsung Art Mode `matte_id` / `portrait_matte_id` value.
    var samsungMatteID: String {
        guard style != .none else { return "none" }
        let selectedColor = color ?? .polar
        return "\(style.rawValue)_\(selectedColor.rawValue)"
    }
}
