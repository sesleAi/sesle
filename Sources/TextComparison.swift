import Foundation

func normalizeWords(_ text: String) -> [String] {
    let lowered = text.lowercased()
    var cleaned = ""
    for scalar in lowered.unicodeScalars {
        if CharacterSet.alphanumerics.contains(scalar) || scalar == "'" {
            cleaned.unicodeScalars.append(scalar)
        } else {
            cleaned.append(" ")
        }
    }
    return cleaned.split(whereSeparator: { $0 == " " }).map(String.init)
}

func editDistance<T: Equatable>(_ a: [T], _ b: [T]) -> Int {
    if a.isEmpty { return b.count }
    if b.isEmpty { return a.count }
    var previous = Array(0...b.count)
    var current = [Int](repeating: 0, count: b.count + 1)
    for i in 1...a.count {
        current[0] = i
        for j in 1...b.count {
            let cost = a[i - 1] == b[j - 1] ? 0 : 1
            current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
        }
        swap(&previous, &current)
    }
    return previous[b.count]
}
