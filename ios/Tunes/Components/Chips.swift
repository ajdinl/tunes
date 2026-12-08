import SwiftUI

/// One choice from a row of chips (genre, period, category…), scrolling sideways.
struct Chips<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let label: LocalizedStringKey
        var id: Value { value }
    }

    let options: [Option]
    @Binding var selection: Value
    @Environment(Appearance.self) private var appearance

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    let picked = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(option.label)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .foregroundStyle(picked ? appearance.ink : .primary)
                            .background(.accent(when: picked, else: .fill.tertiary), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        .listRowSeparator(.hidden)
    }
}

/// Chips whose labels are the names themselves (genres, countries).
typealias NameChip = Chips<String>.Option

extension Chips.Option where Value == String {
    /// A chip whose label is the name itself (genres aren't translated).
    init(_ value: String, _ label: String) {
        self.value = value
        self.label = LocalizedStringKey(label)
    }
}
