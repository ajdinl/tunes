import SwiftUI

extension ShapeStyle where Self == AnyShapeStyle {
    /// The accent color (the environment's tint) when `on`, else `other`: for selected and playing states.
    static func accent(when on: Bool, else other: some ShapeStyle) -> AnyShapeStyle {
        on ? AnyShapeStyle(.tint) : AnyShapeStyle(other)
    }
}
