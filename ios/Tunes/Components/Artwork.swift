import SwiftUI
import TunesKit

/// A cover or station logo, with an icon for the source while it loads (or when there is none).
struct Artwork: View {
    let address: String?
    var source: Source?
    var size: CGFloat?
    var radius: CGFloat = 6

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: Media.imageURL(address), transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: radius))
            .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            Image(systemName: source == .radio ? "radio" : "music.note")
                .font(.system(size: (size ?? 120) * 0.35))
                .foregroundStyle(.secondary)
        }
    }
}
