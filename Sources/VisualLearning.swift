import Foundation

/// One utterance can contribute at most one labelled crop sequence, even if edited twice.
struct VisualTake {
    let id = UUID()
    private var sections: [Data?] = []
    private var spans: [Range<Int>] = []
    private var wordCount = 0

    mutating func append(_ segment: Segment, prediction: String) {
        let count = prediction.split(separator:" ").count
        if segment.overlap && !sections.isEmpty { sections[sections.count-1] = nil }
        let eligible = !segment.overlap && (2...28).contains(count)
            && segment.pixels.count % Timeline.bytes == 0
            && (12...175).contains(segment.pixels.count / Timeline.bytes)
        sections.append(eligible ? segment.pixels : nil)
        spans.append(wordCount..<(wordCount+count))
        wordCount += count
    }

    private func words(_ text: String) -> [String]? {
        guard text.utf8.count <= 4096 else { return nil }
        let tokens = text.lowercased().replacingOccurrences(of:"’",with:"'")
            .split(whereSeparator:\.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:\"“”")) }
        guard tokens.allSatisfy({ word in
            (1...24).contains(word.count) && word.first?.isLetter == true &&
            word.allSatisfy { $0 == "'" || ("a"..."z").contains($0) }
        }) else { return nil }
        return tokens
    }

    func label(raw: String, shown: String, edited: String) -> Phrase? {
        guard let a = words(raw), let b = words(shown), let c = words(edited),
              wordCount == a.count, a.count == b.count, b != c, a != c else { return nil }
        let range: Range<Int>
        let part: Int
        if sections.count == 1 {
            guard (2...28).contains(c.count), abs(c.count-b.count) <= 1 else { return nil }
            range = c.indices
            part = 0
            // Avoid treating an extra thought at the end of a message as a transcription label.
            if c.count != b.count {
                guard c.first == b.first && c.last == b.last else { return nil }
            }
        } else {
            // Avoid guessing timestamps when edits shifted a boundary or changed two sections.
            guard b.count == c.count, let first = b.indices.first(where:{ b[$0] != c[$0] }),
                  let i = spans.firstIndex(where:{ $0.contains(first) }) else { return nil }
            part = i
            range = spans[i]
            guard b.indices.allSatisfy({ range.contains($0) || b[$0] == c[$0] }) else { return nil }
        }
        guard let pixels = sections[part] else { return nil }
        // Never silently promote a text-memory substitution to visual ground truth.
        guard a[spans[part]].elementsEqual(b[spans[part]]) else { return nil }
        let label = c[range].joined(separator:" ")
        let expected = a[spans[part]].joined(separator:" ")
        let score = WordScore(expected,label)
        guard label.utf8.count <= 180, score.errors > 0,
              score.errors <= min(3,score.words / 2),
              pixels.count / Timeline.bytes >= 3 * range.count else { return nil }
        return Phrase(text: label,pixels:pixels)
    }
}

struct VisualBatch {
    struct Item {
        let id: UUID
        let phrase: Phrase
        let time: TimeInterval
    }
    static let size = 6
    private(set) var items: [Item] = []

    mutating func expire(at time: TimeInterval) {
        items.removeAll { time - $0.time >= 3600 }
    }

    mutating func update(_ id: UUID, _ phrase: Phrase?, at time: TimeInterval) {
        expire(at: time)
        items.removeAll { $0.id == id }
        guard let phrase else { return }
        items.removeAll { $0.phrase.text == phrase.text }
        items.append(Item(id:id,phrase:phrase,time:time))
        items = Array(items.suffix(12))
    }

    mutating func take(at time:TimeInterval) -> [Phrase]? {
        expire(at:time)
        guard items.count >= Self.size else { return nil }
        let result = items.prefix(Self.size).map(\.phrase)
        items.removeFirst(Self.size)
        return result
    }
}
