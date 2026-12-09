import SwiftUI
import TunesKit

/// SoundCloud in the library: the user's likes, played in SoundCloud's player song after
/// song, and SoundCloud's own website.
struct SoundCloudView: View {
    @AppStorage(Self.likesKey) private var saved: Data?
    @State private var profile = ""
    @State private var connecting = false
    @Environment(Router.self) private var router

    static let likesKey = "tunes.soundcloud.likes"

    private var likes: Track? { saved.flatMap { try? JSONDecoder().decode(Track.self, from: $0) } }

    var body: some View {
        List {
            Group {
                Section {
                    if let likes {
                        TrackRow(track: likes, list: [likes], context: "SoundCloud")
                    } else {
                        TextField("Profile link or name", text: $profile)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            #endif
                            .onSubmit(connect)
                        Button(action: connect) {
                            HStack {
                                Text("Show my likes")
                                if connecting { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(profile.trimmingCharacters(in: .whitespaces).isEmpty || connecting)
                    }
                } header: {
                    Text("Your likes")
                } footer: {
                    Text("They play song after song in SoundCloud's player; the queue shows them all. Only public likes can be read: on SoundCloud, your profile link is under Share.")
                }

                Section {
                    NavigationLink(value: Route.soundcloud(query: "")) {
                        Label("SoundCloud website", systemImage: "safari")
                    }
                } footer: {
                    Text("Find music on SoundCloud's own site and play it in Tunes. Signing in there shows your feed too.")
                }

                if likes != nil {
                    Section {
                        Button("Remove profile", role: .destructive) { saved = nil }
                    }
                }
            }
            .themedRows(grouped: true)
        }
        .navigationTitle("SoundCloud")
    }

    private func connect() {
        let text = profile
        connecting = true
        Task {
            defer { connecting = false }
            do {
                var track = try await SoundCloud.likes(of: text)
                track.title = String(localized: "SoundCloud likes")
                saved = try JSONEncoder().encode(track)
                profile = ""
            } catch {
                router.message = error.userMessage
            }
        }
    }
}
