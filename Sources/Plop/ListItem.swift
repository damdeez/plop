import Foundation

/// A line that starts with a list marker, like `- eggs`, `2. eggs` or `- [x] eggs`.
/// Positions are UTF-16 offsets from the start of the line.
struct ListItem {
    /// Where the space or the x between the brackets is, if the item has a checkbox.
    let box: Int?
    let isChecked: Bool
    /// Where the text after the marker starts.
    let contentStart: Int
    let isEmpty: Bool
    /// What the next item in the list starts with.
    let next: String

    private static let pattern = try! NSRegularExpression(
        pattern: #"^([ \t]*)([-*+•]|\d+[.)])([ \t]+)(?:\[([ xX])\][ \t]*)?"#)

    /// - Parameter line: One line, without its line break.
    init?(_ line: String) {
        let text = line as NSString
        let everything = NSRange(location: 0, length: text.length)
        guard let match = Self.pattern.firstMatch(in: line, range: everything) else { return nil }
        let marker = text.substring(with: match.range(at: 2))
        let boxRange = match.range(at: 4)
        box = boxRange.location == NSNotFound ? nil : boxRange.location
        isChecked = box.map { text.character(at: $0) != UInt16(UInt8(ascii: " ")) } ?? false
        contentStart = match.range.upperBound
        isEmpty = text.substring(from: contentStart).allSatisfy(\.isWhitespace)

        var nextMarker = marker
        if let number = Int(marker.dropLast()), number < Int.max { nextMarker = "\(number + 1)\(marker.suffix(1))" }
        next =
            text.substring(with: match.range(at: 1)) + nextMarker + text.substring(with: match.range(at: 3))
            + (box == nil ? "" : "[ ] ")
    }
}
