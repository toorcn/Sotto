import Foundation

struct ReadIssue: LocalizedError {
    let errorDescription: String?
    init(_ detail: String) { errorDescription = detail }
}

struct MouthFrame {
    let time: Double
    let opening: Double
    let spread: Double
    let pixels: [UInt8]
}

struct Segment {
    let pixels: Data
    let overlap: Bool
}

/// The take clock never resets at a segment boundary. Only a short window of crops is kept.
struct Timeline {
    static let seconds = 120.0
    static let side = 96
    static let bytes = side * side
    static let fps = 25.0
    private static let window = 10.4
    private(set) var frames: [MouthFrame] = []
    private(set) var seen = 0
    private(set) var tracked = 0
    private(set) var lastTime: Double?
    private var start: Double?
    var movementThreshold = 0.052
    private var nextPartial = 1.0
    private var firstMotion: Double?
    private var lastMotion: Double?
    private var pending: [Segment] = []
    private var overlap = false
    private var continuationAfter = -Double.infinity
    private(set) var skipped = false
    private(set) var emitted = 0
    private(set) var splitEnabled = true
    private var lastError: ReadIssue?

    init(splitEnabled: Bool = true) { self.splitEnabled = splitEnabled }

    var elapsed: Double { min(Self.seconds, max(0, (lastTime ?? 0) - (start ?? 0))) }
    var complete: Bool { elapsed >= Self.seconds - 0.00001 }
    var motion: Double {
        guard let t = lastTime, let last = frames.last, t - last.time < 0.14 else { return 0 }
        var lo = last.opening, hi = lo, narrow = last.spread, wide = narrow
        for f in frames.reversed() {
            if t - f.time > 0.33 { break }
            lo = min(lo, f.opening)
            hi = max(hi, f.opening)
            narrow = min(narrow, f.spread)
            wide = max(wide, f.spread)
        }
        return max(hi - lo, (wide - narrow) * 0.6)
    }

    mutating func push(_ frame: MouthFrame?, at time: Double) {
        guard time.isFinite, time > (lastTime ?? -.infinity), !complete else { return }
        if start == nil { start = time }
        lastTime = time
        seen += 1
        if splitEnabled, let prev = frames.last, time - prev.time > 0.46 {
            if let lastMotion, prev.time - lastMotion < 0.25 { skipped = true }
            seal()
            resetWindow()
        }
        guard let frame, frame.pixels.count == Self.bytes else { return }
        frames.append(frame)
        tracked += 1
        if motion > movementThreshold {
            if firstMotion == nil { firstMotion = time }
            lastMotion = time
        }
        guard splitEnabled else { return }
        if let lastMotion, time - lastMotion > 0.57 {
            seal()
            resetWindow(keeping: Array(frames.suffix(5)))
        } else if let onset = firstMotion, time - onset >= Self.window {
            // No pause. Prefer a closed mouth near the end and retain context on both sides.
            let candidates = frames.filter { $0.time >= time - 1.15 && $0.time <= time - 0.25 }
            let cut = candidates.min { $0.opening < $1.opening }?.time ?? time - 0.3
            let end = cut + 0.21
            let rest = frames.filter { $0.time >= cut - 0.21 }
            frames.removeAll { $0.time > end }
            seal()
            resetWindow(keeping: rest)
            overlap = true
            continuationAfter = end
            firstMotion = rest.first?.time
            lastMotion = time
        } else if firstMotion == nil, let first = frames.first, time - first.time > 0.85 {
            frames.removeAll { $0.time < time - 0.5 }
        }
    }

    private mutating func resetWindow(keeping tail: [MouthFrame] = []) {
        frames = tail
        firstMotion = nil
        lastMotion = nil
        overlap = false
        continuationAfter = -.infinity
        nextPartial = elapsed + 1
    }

    mutating func interrupt() {
        if firstMotion != nil { skipped = true }
        seal()
        resetWindow()
    }

    private mutating func seal() {
        guard let firstMotion, let lastMotion, lastMotion > continuationAfter + 0.08 else { return }
        do {
            let data = try packet()
            pending.append(Segment(pixels: data, overlap: overlap))
            emitted += 1
        } catch {
            lastError = ReadIssue(error.localizedDescription)
            if lastMotion - firstMotion > 0.25 { skipped = true }
        }
    }

    mutating func drain() -> [Segment] {
        defer { pending.removeAll(keepingCapacity: true) }
        return pending
    }

    mutating func finish() throws -> [Segment] {
        seal()
        resetWindow()
        if emitted == 0 {
            if let lastError { throw lastError }
            throw ReadIssue(tracked == 0 ? "No one in view. Center yourself in front of your Mac." :
                            "No clear movement. Try mouthing a few words together.")
        }
        return drain()
    }

    mutating func partial() -> Data? {
        guard elapsed >= nextPartial, let lastMotion, let lastTime, lastTime - lastMotion <= 0.28 else { return nil }
        nextPartial = elapsed + (frames.count > 120 ? 1.25 : 0.82)
        return try? packet()
    }

    // A single model call is bounded independently of the two-minute take.
    func packet() throws -> Data {
        guard let first = frames.first, let last = frames.last else {
            throw ReadIssue("Move into view and try again.")
        }
        guard last.time - first.time >= 0.46, frames.count >= 8 else {
            throw ReadIssue("Too short. Wait for the meter, then mouth a short sentence.")
        }
        guard let onset = firstMotion, let offset = lastMotion, offset - onset >= 0.14 else {
            throw ReadIssue("No clear movement. Try mouthing a whole sentence.")
        }
        // Motion uses a trailing 330 ms window. Once motion has settled, avoid feeding
        // that entire silent tail into the language decoder.
        let from = max(first.time, onset - 0.17)
        let to = last.time - offset > 0.41 ? max(from + 0.46, offset - 0.17) : min(last.time, offset + 0.18)
        let usable = frames.filter { $0.time >= from - 0.06 && $0.time <= to + 0.06 }
        guard usable.count >= max(2, Int((to - from) * 9)),
              !zip(usable, usable.dropFirst()).contains(where: { $1.time - $0.time > 0.52 }) else {
            throw ReadIssue("Tracking was interrupted. Try again in good light.")
        }
        let count = Int(((to - from) * Self.fps).rounded()) + 1
        guard (12...320).contains(count) else { throw ReadIssue("Couldn’t read this section.") }
        var data = Data(capacity: count * Self.bytes)
        var i = 0
        for n in 0..<count {
            let t = from + Double(n) / Self.fps
            while i + 1 < usable.count && abs(usable[i + 1].time - t) <= abs(usable[i].time - t) { i += 1 }
            data.append(contentsOf: usable[i].pixels)
        }
        return data
    }
}

struct DraftPart {
    let choices: [String]
    let overlap: Bool
    var selected = 0

    static func join(_ parts: [DraftPart]) -> String {
        var words: [String] = []
        for part in parts {
            var next = part.choices[part.selected].split(separator: " ").map(String.init)
            if part.overlap {
                let n = min(4, words.count, next.count)
                for length in stride(from: n, through: 1, by: -1) {
                    let suffix = words.suffix(length).map { $0.lowercased() }
                    if suffix == next.prefix(length).map({ $0.lowercased() }) {
                        next.removeFirst(length)
                        break
                    }
                }
            }
            words.append(contentsOf: next)
        }
        return words.joined(separator: " ")
    }
}
