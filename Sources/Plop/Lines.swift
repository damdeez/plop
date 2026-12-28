import Foundation

extension String {
    /// Where each line starts, as UTF-16 offsets, which is how AppKit's text system counts.
    /// There's always at least one, and a line break at the end starts an empty last line.
    var lineStarts: [Int] {
        let text = self as NSString
        var starts = [0]
        var index = 0
        while index < text.length {
            var end = 0
            var contentsEnd = 0
            text.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: index, length: 0))
            if contentsEnd < end { starts.append(end) }
            index = end
        }
        return starts
    }
}

extension [Int] {
    /// The index of the last element that isn't greater than `value`, in an ascending array
    /// whose first element isn't either.
    func lastIndex(notAfter value: Int) -> Int {
        var low = 0
        var high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle] > value { high = middle } else { low = middle + 1 }
        }
        return low - 1
    }
}
