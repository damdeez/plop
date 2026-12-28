import Foundation

enum WebLink {
    static let pattern = #"\bhttps?://[^\s<>"]+"#
    private static let regex = try! NSRegularExpression(pattern: pattern)

    /// The web address at a UTF-16 offset in a line, without the punctuation of the sentence around it.
    static func url(in line: String, at offset: Int) -> URL? {
        let everything = NSRange(location: 0, length: (line as NSString).length)
        guard
            let match = regex.matches(in: line, range: everything).first(where: { $0.range.contains(offset) })
        else { return nil }
        var address = (line as NSString).substring(with: match.range)
        while let last = address.last {
            // Some addresses do end in a bracket, like /wiki/Plop_(sound).
            let closesNothing = last == ")" && address.count { $0 == ")" } > address.count { $0 == "(" }
            guard closesNothing || ".,;:!?'`]}".contains(last) else { break }
            address.removeLast()
        }
        guard offset < match.range.location + address.utf16.count else { return nil }
        return URL(string: address)
    }
}
