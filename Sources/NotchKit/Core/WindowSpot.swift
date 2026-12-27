import CoreGraphics

/// Where Arrange puts the window you're using.
public enum WindowSpot: String, CaseIterable, Sendable, Identifiable {
    case left, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, middleThird, rightThird
    case full, centre

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .left: String(localized: "Left half")
        case .right: String(localized: "Right half")
        case .top: String(localized: "Top half")
        case .bottom: String(localized: "Bottom half")
        case .topLeft: String(localized: "Top left")
        case .topRight: String(localized: "Top right")
        case .bottomLeft: String(localized: "Bottom left")
        case .bottomRight: String(localized: "Bottom right")
        case .leftThird: String(localized: "Left third")
        case .middleThird: String(localized: "Middle third")
        case .rightThird: String(localized: "Right third")
        case .full: String(localized: "Fill screen")
        case .centre: String(localized: "Centre")
        }
    }

    /// The part of the screen it fills, 0…1 from the top left.
    public var share: CGRect {
        switch self {
        case .left: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .right: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .top: CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottom: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: CGRect(x: 0, y: 0, width: 1.0 / 3, height: 1)
        case .middleThird: CGRect(x: 1.0 / 3, y: 0, width: 1.0 / 3, height: 1)
        case .rightThird: CGRect(x: 2.0 / 3, y: 0, width: 1.0 / 3, height: 1)
        case .full: CGRect(x: 0, y: 0, width: 1, height: 1)
        case .centre: CGRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8)
        }
    }

    /// The window's frame inside `area`. Edges are rounded, not sizes, so neighbours meet exactly.
    public func frame(in area: CGRect) -> CGRect {
        let left = (area.minX + share.minX * area.width).rounded(), right = (area.minX + share.maxX * area.width).rounded()
        let top = (area.minY + share.minY * area.height).rounded(), bottom = (area.minY + share.maxY * area.height).rounded()
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Of these screens, the one holding most of the window.
    static func home(of window: CGRect, in areas: [CGRect]) -> Int? {
        func overlap(_ area: CGRect) -> CGFloat { let both = area.intersection(window); return both.isNull ? 0 : both.width * both.height }
        return areas.indices.max { overlap(areas[$0]) < overlap(areas[$1]) }
    }
}
