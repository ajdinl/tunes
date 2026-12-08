import SwiftUI
import TunesKit

/// Theme, accent color, Now Playing background, music sources, Home sections, the offline
/// buffer and language.
struct SettingsView: View {
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var appearance = appearance
        List {
            Group {
                Section("Theme") {
                    ForEach(Appearance.Theme.allCases) { theme in
                        Choice(selected: appearance.theme == theme) { appearance.theme = theme } label: {
                            Label {
                                Text(theme.name)
                            } icon: {
                                Circle()
                                    .fill(Color(theme.background))
                                    .strokeBorder(.secondary, lineWidth: 1)
                                    .frame(width: 22, height: 22)
                            }
                        }
                    }
                }

                Section {
                    AccentGrid()
                } header: {
                    Text("Accent color")
                }

                Section("Now playing background") {
                    Picker("Now playing background", selection: $appearance.nowBackground) {
                        ForEach(Appearance.NowBackground.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    ForEach(Appearance.hideableSources, id: \.self) { source in
                        Toggle(isOn: Binding(
                            get: { appearance.shows(source) },
                            set: { on in
                                if on { appearance.hidden.remove(source) } else { appearance.hidden.insert(source) }
                            }
                        )) {
                            Text(source == .radio ? String(localized: "Radio") : source.name)
                        }
                    }
                } header: {
                    Text("Music sources")
                } footer: {
                    Text("Sources you turn off disappear from the menu, Search, Discover and Home. Songs you saved from them keep playing.")
                }

                Section {
                    NavigationLink("Home screen") { HomeSectionsView().themedScreen() }
                }

                BufferSection()

                #if os(iOS)
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        LabeledContent("Language", value: Self.languageName)
                    }
                    .foregroundStyle(.primary)
                } footer: {
                    Text("Tunes uses your iPhone's language. To choose another one just for Tunes, tap here and pick it under Language.")
                }
                #endif
            }
            .themedRows(grouped: true)
        }
        .navigationTitle("Settings")
    }

    private static var languageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: code).localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }
}

/// A row that is picked from several, with a checkmark.
private struct Choice<Label: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            HStack {
                label.foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The accent presets, "from the cover" and a custom color.
private struct AccentGrid: View {
    @Environment(Appearance.self) private var appearance

    private static let names: [String: LocalizedStringKey] = [
        "amber": "Amber", "coral": "Coral", "pink": "Pink", "violet": "Violet",
        "blue": "Blue", "teal": "Teal", "green": "Green", "lime": "Lime",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                ForEach(Palette.presets, id: \.id) { preset in
                    swatch(preset.id, color: Color(appearance.isLight ? preset.light : preset.dark),
                           name: Self.names[preset.id] ?? "Custom")
                }
            }
            Divider()
            Choice(selected: appearance.accent == "cover") { appearance.accent = "cover" } label: {
                Label("From the cover", systemImage: "photo")
            }
            ColorPicker(selection: custom, supportsOpacity: false) {
                HStack {
                    Label("Custom color", systemImage: "eyedropper")
                    if appearance.accent.hasPrefix("#") {
                        Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func swatch(_ id: String, color: Color, name: LocalizedStringKey) -> some View {
        let picked = appearance.accent == id
        return Button {
            appearance.accent = id
        } label: {
            Circle()
                .fill(color)
                .frame(width: 40, height: 40)
                .overlay {
                    if picked { Image(systemName: "checkmark").font(.headline).foregroundStyle(appearance.ink) }
                }
                .padding(3)
                .overlay { Circle().strokeBorder(picked ? color : .clear, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    /// The custom color, stored as "#rrggbb" like the web app.
    private var custom: Binding<Color> {
        Binding {
            appearance.accentColor
        } set: { color in
            let c = color.rgb
            appearance.accent = RGB(c.r, c.g, c.b).hex
        }
    }
}

/// Which Home sections show, and in what order.
private struct HomeSectionsView: View {
    @Environment(Appearance.self) private var appearance

    var body: some View {
        @Bindable var appearance = appearance
        List {
            Group {
                Section {
                    ForEach($appearance.home, id: \.section) { $entry in
                        Toggle(isOn: $entry.on) { Text(entry.section.name) }
                    }
                    .onMove { appearance.home.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Drag to change the order.")
                }
            }
            .themedRows(grouped: true)
        }
        .alwaysEditing()
        .navigationTitle("Home screen")
    }
}

/// The offline buffer: on or off, how many songs ahead, how much space, and emptying it.
private struct BufferSection: View {
    @Environment(Player.self) private var player

    private static let limits = [500, 1000, 2000, 5000]

    var body: some View {
        @Bindable var buffer = player.buffer
        Section {
            Toggle("Keep the next songs on the phone", isOn: $buffer.settings.enabled)
            if buffer.settings.enabled {
                Stepper(value: $buffer.settings.ahead, in: 1...5) {
                    LabeledContent("Songs to keep ahead", value: "\(buffer.settings.ahead)")
                }
                Picker("Space for the buffer", selection: $buffer.settings.limitMB) {
                    ForEach(Self.limits, id: \.self) { Text(Self.size(Int64($0) * 1_000_000)).tag($0) }
                }
            }
            LabeledContent("Used", value: Self.size(buffer.totalBytes))
            if !buffer.entries.isEmpty {
                Button("Empty the buffer", role: .destructive) { buffer.clear() }
            }
        } header: {
            Text("Offline playback")
        } footer: {
            Text("The song that plays and the next ones are kept on the phone, so music goes on through a tunnel or a dropped connection. Songs you haven't played for 3 days are deleted automatically. Mixcloud plays only in its own player and is never kept.")
        }
    }

    private static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
