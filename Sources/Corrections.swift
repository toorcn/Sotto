import Foundation
import CryptoKit

/// Stores short replacements and hashes of their context. Never writes the surrounding draft.
struct CorrectionMemory {
    private struct Rule: Codable {
        var key: String
        var replacement: String
        var hits: Int
    }
    private var rules: [Rule]
    private let url: URL
    private(set) var saveFailed = false
    var count: Int { rules.count }
    static let location = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Sotto/corrections-v1.json")

    init(url: URL = Self.location) {
        self.url = url
        let decoded = (try? JSONDecoder().decode([Rule].self, from: Data(contentsOf: url))) ?? []
        rules = Array(decoded.filter { Self.safe($0.replacement) }.suffix(150))
    }

    private static func safe(_ word: String) -> Bool {
        (1...24).contains(word.count) && word.first?.isLetter == true &&
        word.allSatisfy { $0.isLetter || "'’-".contains($0) }
    }

    private static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static func stem(_ word: String) -> String {
        word.trimmingCharacters(in: .punctuationCharacters)
    }

    private static func key(_ tokens: [String], _ i: Int) -> String {
        let context = [i-1,i,i+1].map { tokens.indices.contains($0) ? stem(tokens[$0]).lowercased() : "" }
        return Data(SHA256.hash(data: Data(context.joined(separator: "\u{1f}").utf8))).base64EncodedString()
    }

    private mutating func save() {
        do {
            let fm = FileManager.default
            if rules.isEmpty {
                if fm.fileExists(atPath:url.path) { try fm.removeItem(at:url) }
            } else {
                try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,
                                       attributes:[.posixPermissions:0o700])
                let data = try JSONEncoder().encode(rules)
                let tmp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
                defer { try? fm.removeItem(at:tmp) }
                guard fm.createFile(atPath:tmp.path,contents:data,attributes:[.posixPermissions:0o600]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                if fm.fileExists(atPath:url.path) { _ = try fm.replaceItemAt(url, withItemAt:tmp) }
                else { try fm.moveItem(at:tmp,to:url) }
            }
            saveFailed = false
        } catch { saveFailed = true }
    }

    mutating func clear() { rules.removeAll(); save() }

    /// Only learn small, aligned substitutions. Do not memorize new messages or appended prose.
    mutating func learn(original: String, displayed: String, edited: String) {
        guard !original.isEmpty, displayed != edited, max(original.count,edited.count) <= 2048 else { return }
        let raw = Self.words(original), shown = Self.words(displayed), revised = Self.words(edited)
        guard raw.count == shown.count, shown.count == revised.count, !shown.isEmpty else { return }
        let changes = raw.indices.filter { Self.stem(shown[$0]) != Self.stem(revised[$0]) }
        guard !changes.isEmpty, changes.count <= 3, changes.count <= max(1, raw.count / 2) else { return }
        for i in changes {
            let from = Self.stem(raw[i]), to = Self.stem(revised[i])
            guard Self.safe(from), Self.safe(to), !revised[i].contains("@"),
                  !revised[i].contains("/"), !revised[i].contains("#") else { continue }
            let key = Self.key(raw,i)
            let old = rules.first { $0.key == key }
            rules.removeAll { $0.key == key }
            if from != to {
                let hits = old?.replacement == to ? min(100,(old?.hits ?? 0)+1) : 1
                rules.append(Rule(key:key,replacement:to,hits:hits))
            }
        }
        rules = Array(rules.suffix(150))
        save()
    }

    func apply(_ text: String) -> String {
        guard !rules.isEmpty else { return text }
        let tokens = Self.words(text)
        return tokens.indices.map { i in
            let word = tokens[i]
            let mark = Self.key(tokens,i)
            guard let r = rules.last(where: { $0.key == mark }),
                  tokens.count > 1 || r.hits >= 2,
                  let range = word.range(of: Self.stem(word)) else { return word }
            return word.replacingCharacters(in:range,with:r.replacement)
        }.joined(separator:" ")
    }
}

struct DraftOrigin {
    let raw: String
    let shown: String
    let prefix: String

    func correction(_ text: String, memory: inout CorrectionMemory) {
        guard text.hasPrefix(prefix) else { return }
        memory.learn(original:raw, displayed:shown, edited:String(text.dropFirst(prefix.count)))
    }
}
