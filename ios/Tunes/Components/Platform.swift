import SwiftUI

// The few places where the iPhone and the Mac differ, so the screens themselves stay shared.

#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
typealias PlatformView = UIView
typealias ViewRepresentable = UIViewRepresentable
#else
import AppKit
typealias PlatformImage = NSImage
typealias PlatformView = NSView
typealias ViewRepresentable = NSViewRepresentable
#endif

enum Platform {
    #if os(iOS)
    static let isMac = false
    #else
    static let isMac = true
    #endif
}

extension View {
    /// A title that sits in the bar instead of above the list (iPhone).
    func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// The search field: under the title on the iPhone (at the bottom it gives way to the mini
    /// player), in the toolbar on the Mac.
    func searchField(text: Binding<String>, prompt: LocalizedStringKey) -> some View {
        #if os(iOS)
        searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(prompt))
        #else
        searchable(text: text, prompt: Text(prompt))
        #endif
    }

    /// At least 44 × 44 points that take the tap or click, not just the icon (Apple's minimum).
    func hitTarget() -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(.rect)
    }

    /// Rows that can always be dragged into a new order (the Mac lets them be dragged anyway).
    func alwaysEditing() -> some View {
        #if os(iOS)
        environment(\.editMode, .constant(.active))
        #else
        self
        #endif
    }
}

extension Color {
    /// The color as sRGB components, 0…255.
    var rgb: (r: Double, g: Double, b: Double) {
        let c = resolve(in: EnvironmentValues())
        return (Double(c.red) * 255, Double(c.green) * 255, Double(c.blue) * 255)
    }
}
