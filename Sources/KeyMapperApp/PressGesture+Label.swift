import Foundation
import KeyMapperCore

extension PressGesture {
    public var label: String {
        switch self {
        case .single: return String(localized: "Single press")
        case .double: return String(localized: "Double press")
        case .triple: return String(localized: "Triple press")
        }
    }
}
