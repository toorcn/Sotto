import Foundation

/// Word accuracy = 1 − word error rate. Count substitutions, omissions and additions.
struct WordScore {
    let heard: String
    let words: Int
    let errors: Int
    let matched: Set<Int>
    let extra: Int
    var percent: Int { Self.percent(errors, words) }
    static func percent(_ errors: Int, _ words: Int) -> Int {
        guard words > 0 else { return 0 }
        return Int((100 * Double(max(0, words - errors)) / Double(words)).rounded())
    }

    init(_ phrase: String, _ reading: String) {
        func tokens(_ s: String) -> [String] {
            s.lowercased().replacingOccurrences(of: "’", with: "'")
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        }
        heard = reading
        let a = tokens(phrase), b = tokens(reading)
        words = a.count
        var d = Array(repeating: Array(0...b.count), count: a.count+1)
        for i in a.indices {
            d[i+1][0] = i+1
            for j in b.indices {
                d[i+1][j+1] = min(d[i][j]+(a[i] == b[j] ? 0 : 1), d[i+1][j]+1, d[i][j+1]+1)
            }
        }
        var i = a.count, j = b.count, right = Set<Int>(), added = 0
        errors = d[i][j]
        while i > 0 || j > 0 {
            if i > 0 && j > 0 && a[i-1] == b[j-1] {
                right.insert(i-1); i -= 1; j -= 1
            } else if i > 0 && j > 0 && d[i][j] == d[i-1][j-1]+1 {
                i -= 1; j -= 1
            } else if i > 0 && d[i][j] == d[i-1][j]+1 { i -= 1 }
            else { j -= 1; added += 1 }
        }
        matched = right
        extra = added
    }
}

struct PracticeLog: Codable {
    var rounds = 0
    var saved = 0
    var before = 0
    var after = 0
    var words = 0
    static let storageKey = "practiceScores.v1"

    static func load(_ store: UserDefaults = .standard) -> Self {
        guard let data = store.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }
    mutating func record(before: Int, after: Int, words: Int, kept: Bool, store: UserDefaults = .standard) {
        self.before = before
        self.after = kept ? after : before
        self.words = words
        rounds += 1
        if kept { saved += 1 }
        store.set(try? JSONEncoder().encode(self), forKey: Self.storageKey)
    }
    var result: String {
        "\(WordScore.percent(before,words))% → \(WordScore.percent(after,words))%"
    }
}
