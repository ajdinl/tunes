import SwiftUI
import TunesKit

/// Something fetched from a source.
enum Loadable<Value> {
    case loading
    case failed(String)
    case loaded(Value)

    var value: Value? {
        if case .loaded(let v) = self { v } else { nil }
    }
}

extension Binding {
    /// Fetches into this state; an answer that arrives after the screen moved on is dropped.
    @MainActor
    func load<T: Sendable>(_ work: @Sendable () async throws -> T) async where Value == Loadable<T> {
        wrappedValue = .loading
        do {
            let value = try await work()
            if !Task.isCancelled { wrappedValue = .loaded(value) }
        } catch {
            if !Task.isCancelled { wrappedValue = .failed(error.userMessage) }
        }
    }
}

/// List rows for a `Loadable`: a spinner, an error with Try again, or the content.
struct LoadableRows<Value, Content: View>: View {
    let state: Loadable<Value>
    var failure: LocalizedStringKey = "Not responding"
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        switch state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .listRowSeparator(.hidden)
        case .failed(let message):
            ContentUnavailableView {
                Label(failure, systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again", action: retry)
            }
            .listRowSeparator(.hidden)
        case .loaded(let value):
            content(value)
        }
    }
}

extension Error {
    /// What to tell the user: a source's own message (translated), or the system's.
    var userMessage: String {
        if let source = self as? SourceError { return String(localized: String.LocalizationValue(source.message)) }
        return localizedDescription
    }
}
