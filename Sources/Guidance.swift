import Foundation

/// Only this small summary crosses from the capture queue into the UI.
struct Sight {
    enum Hint {
        case idle, missing, multiple, left, right, up, down, closer, back, straight, level, dim, glare, optimal
        var title: String {
            switch self {
            case .idle: return "Ready to dictate"
            case .missing: return "Move into view"
            case .multiple: return "One person at a time"
            case .left: return "Move left"
            case .right: return "Move right"
            case .up: return "Sit a little higher"
            case .down: return "Sit a little lower"
            case .closer: return "Move closer"
            case .back: return "Move back a little"
            case .straight: return "Look straight ahead"
            case .level: return "Level your head"
            case .dim: return "Add light in front"
            case .glare: return "Reduce glare"
            case .optimal: return "Great position"
            }
        }
        var symbol: String {
            switch self {
            case .left: return "arrow.left"
            case .right: return "arrow.right"
            case .up: return "arrow.up"
            case .down: return "arrow.down"
            case .closer: return "arrow.down.right.and.arrow.up.left"
            case .back: return "arrow.up.left.and.arrow.down.right"
            case .dim, .glare: return "sun.max.fill"
            case .optimal: return "checkmark.circle.fill"
            case .level: return "level"
            default: return "scope"
            }
        }
    }
    var hint: Hint = .idle
    var alignment = 0.0
    var distance = 0.0
    var light = 0.0
    var elapsed = 0.0
    var brightness: Double?
    var progress = 0.0
    var lightLabel: String {
        guard let brightness else { return "Lighting" }
        return "Light " + String(Int((brightness / 2.55).rounded())) + "%"
    }
    var visible: Bool { alignment > 0 && hint != .idle && hint != .missing && hint != .multiple }
    var quality: Double { visible ? min(alignment, distance, light) : 0 }
    var clock: String { String(format: "%d:%02d", Int(elapsed)/60, Int(elapsed)%60) }
}

struct Guidance {
    var baseline: Baseline?
    init(baseline: Baseline? = nil) { self.baseline = baseline }
    private var sceneLevel: Double?
    // Coordinates are normalized in the unmirrored sensor image. Directions are the user's.
    struct Reading {
        let x, y, eyeSpan, tilt, turn, brightness: Double
    }
    private var previous: Reading?
    private var current = Sight()
    private var candidate: Sight.Hint = .idle
    private var since = 0.0

    mutating func update(_ input: Reading?, multiple: Bool, time: Double, scene: Double? = nil) -> Sight {
        if let scene { sceneLevel = (sceneLevel ?? scene)*0.8 + scene*0.2 }
        guard let input, !multiple else {
            previous = nil
            current = Sight(hint: multiple ? .multiple : .missing)
            if !multiple, let value = sceneLevel {
                current.brightness = value
                if value < 39 { current.hint = .dim }
                if value > 230 { current.hint = .glare }
            }
            candidate = current.hint
            return current
        }
        let old = previous ?? input
        func blend(_ a: Double, _ b: Double) -> Double { a + 0.27 * (b-a) }
        let p = Reading(x: blend(old.x,input.x), y: blend(old.y,input.y),
                        eyeSpan: blend(old.eyeSpan,input.eyeSpan), tilt: blend(old.tilt,input.tilt),
                        turn: blend(old.turn,input.turn), brightness: blend(old.brightness,input.brightness))
        previous = p
        func score(_ value: Double, _ ideal: Double, _ poor: Double) -> Double {
            max(0.12, min(1, 1 - (value - ideal) / (poor - ideal)))
        }
        let ax = score(abs(p.x-0.5), 0.115, 0.39)
        let ay = score(abs(p.y-0.5), 0.115, 0.38)
        let angle = min(score(p.tilt,0.10,0.50), score(p.turn,0.10,0.46))
        let ideal = min(0.245,max(0.135,baseline?.span ?? 0.196))
        let distance = min(score(p.eyeSpan,max(0.122,ideal*0.73),0.033), score(p.eyeSpan,min(0.28,ideal*1.28),0.39))
        let target = min(106,max(70,(baseline?.brightness ?? 117)*0.65))
        let light = min(score(p.brightness,target,14), score(p.brightness,204,255))
        current.brightness = p.brightness
        let alignment = min(ax,ay,angle)
        let low = min(alignment, distance, light)
        let hint: Sight.Hint
        if p.brightness < 39 { hint = .dim }
        else if p.brightness > 230 { hint = .glare }
        else if low >= (current.hint == .optimal ? 0.71 : 0.78) { hint = .optimal }
        else if low == ax { hint = p.x < 0.5 ? .left : .right }
        else if low == ay { hint = p.y < 0.5 ? .down : .up }
        else if low == angle { hint = p.turn > 0.18 ? .straight : .level }
        else if low == distance { hint = p.eyeSpan < ideal ? .closer : .back }
        else { hint = p.brightness < target ? .dim : .glare }
        if candidate != hint { candidate = hint; since = time }
        if !current.visible || time - since >= 0.16 { current.hint = hint }
        current.alignment = alignment
        current.light = light
        current.distance = distance
        return current
    }
}

struct Baseline: Codable {
    let span, brightness, movement: Double
    static let key = "positionBaseline"
    static var saved: Baseline? {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(Self.self, from: data)
        }
        set {
            if let value = newValue { UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey:key) }
            else { UserDefaults.standard.removeObject(forKey:key) }
        }
    }
}

struct RestCheck {
    private var samples: [(Double,Double,Double,Double)] = []
    private(set) var progress = 0.0
    mutating func add(_ reading: Guidance.Reading?, opening: Double, time: Double, good: Bool) -> Baseline? {
        guard let r = reading, good, opening < 0.15 else {
            samples.removeAll(); progress = 0; return nil
        }
        if let prev = samples.last, time-prev.0 > 0.22 || abs(prev.1-r.eyeSpan) > 0.022 ||
            abs(prev.2-r.brightness) > 23 || abs(prev.3-opening) > 0.05 { samples.removeAll() }
        samples.append((time,r.eyeSpan,r.brightness,opening))
        progress = min(1,(time-samples[0].0)/2)
        guard progress == 1, samples.count >= 25 else { return nil }
        let n = samples.count
        let gap = samples.map { $0.3 }.sorted()
        let jitter = gap[n*9/10] - gap[n/10]
        return Baseline(span: samples.map { $0.1 }.sorted()[n/2], brightness:samples.map { $0.2 }.sorted()[n/2],
                        movement:min(0.085,max(0.042,0.035+1.4*jitter)))
    }
}
