import Foundation

/// A JSON value that may arrive as a string, a number or a boolean
/// (hearthis.at sends numbers as strings; saved web data has years as either).
struct Loose: Decodable, Sendable {
    let string: String

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { string = s }
        else if let i = try? c.decode(Int.self) { string = String(i) }
        else if let d = try? c.decode(Double.self) { string = String(d) }
        else if let b = try? c.decode(Bool.self) { string = b ? "1" : "0" }
        else { string = "" }
    }

    var number: Double? { Double(string.trimmingCharacters(in: .whitespaces)) }
}

/// Decodes a list and skips the items that don't fit, instead of failing the whole list.
struct LossyList<Element: Decodable>: Decodable {
    let items: [Element]

    init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var items: [Element] = []
        while !c.isAtEnd {
            if let item = try? c.decode(Element.self) { items.append(item) }
            else { _ = try? c.decode(Skip.self) }
        }
        self.items = items
    }

    /// Accepts any value, so the container moves past an item that didn't fit.
    private struct Skip: Decodable {
        init(from decoder: any Decoder) throws {}
    }
}

/// `{ "data": [...] }`, the envelope Audius and Mixcloud use.
struct DataList<Element: Decodable>: Decodable {
    let data: LossyList<Element>?
    var items: [Element] { data?.items ?? [] }
}
