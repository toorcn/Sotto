import Foundation
import AppKit
import Carbon

@main
struct TimeTests {
    static func main() throws {
        func clip(fps: Double, gap: Range<Int> = 0..<0, still: Bool = false,
                  count: Int? = nil) -> Timeline {
            var track = Timeline()
            for i in 0..<(count ?? Int(2*fps+1)) {
                let time = Double(i)/fps
                let frame = MouthFrame(time: time, opening: still ? 0.04 : 0.13 + 0.12 * sin(14 * time),
                                       spread:0.9, pixels:Array(repeating:UInt8(i % 255),count:Timeline.bytes))
                track.push(gap.contains(i) ? nil : frame, at: time)
            }
            return track
        }
        func reject(_ track: Timeline) {
            var take = track
            do { _ = try take.finish(); fatalError("Expected bad input to be rejected") }
            catch is ReadIssue { } catch { fatalError("Unexpected \(error)") }
        }
        reject(Timeline())
        reject(clip(fps:25, still:true))
        reject(clip(fps:25, count:8))
        reject(clip(fps:6))
        for rate in [20.0,25,30] {
            var t = clip(fps:rate)
            let data = try t.packet()
            precondition(data.count == 51*Timeline.bytes)
            precondition(data[25*Timeline.bytes] == UInt8(rate))
            precondition(t.partial() != nil && t.partial() == nil)
            let prior = t.seen
            t.push(nil, at: 0.5)
            t.push(nil, at: .nan)
            precondition(t.seen == prior)
        }
        let briefGap = try clip(fps:25,gap:8..<11).packet()
        precondition(briefGap.count == 51*Timeline.bytes)
        var gap = clip(fps:25,gap:40..<185,count:260)
        let recovered = try gap.finish()
        precondition(recovered.count == 2 && gap.skipped && gap.elapsed > 10)
        var long = clip(fps:25, count:3300)
        let chunks = try long.finish()
        precondition(long.elapsed == 120 && long.seen == 3001 && long.complete && !long.skipped)
        precondition(chunks.count > 10 && !chunks[0].overlap && chunks[1].overlap)
        var last = -1
        for section in chunks {
            let pixels = section.pixels
            precondition(pixels.count <= 320 * Timeline.bytes)
            var first = Int(pixels[0])
            while first < last - 14 { first += 255 }
            precondition(first <= last+1)
            for n in 0..<(pixels.count / Timeline.bytes) {
                precondition(Int(pixels[n * Timeline.bytes]) == (first+n)%255)
            }
            last = first + pixels.count / Timeline.bytes - 1
        }
        precondition(last == 3000)
        let a = DraftPart(choices:["We meet at noon"],overlap:false)
        let b = DraftPart(choices:["At noon tomorrow"],overlap:true)
        precondition(DraftPart.join([a,b]) == "We meet at noon tomorrow")
        precondition(DraftPart.join([a,a]) == "We meet at noon We meet at noon")
        print("Passed 120 s continuity, resampling, pause recovery, repeated words and overlap checks.")
        try position()
        try keys()
        try corrections()
        let sentence = "We really don't walk anymore"
        let wrong = WordScore(sentence, "We really don't want anymore")
        precondition(wrong.percent == 80 && wrong.errors == 1 && !wrong.matched.contains(3))
        precondition(WordScore(sentence,"we REALLY don’t walk anymore!").percent == 100)
        precondition(WordScore(sentence,"we don't walk anymore").percent == 80)
        let extra = WordScore(sentence,"we really really don't walk anymore")
        precondition(extra.extra == 1 && extra.percent == 80)
        precondition(WordScore(sentence,"").percent == 0)
        precondition(WordScore("go","no no no").percent == 0)
        let name = "test.score." + UUID().uuidString
        let store = UserDefaults(suiteName:name)!
        defer { store.removePersistentDomain(forName:name) }
        var log = PracticeLog()
        log.record(before:7,after:4,words:20,kept:true,store:store)
        precondition(PracticeLog.load(store).result == "65% → 80%")
        log.record(before:4,after:7,words:20,kept:false,store:store)
        let saved = PracticeLog.load(store)
        precondition(saved.after == 4 && saved.rounds == 2 && saved.saved == 1)
        print("Passed word alignment, extra and missing words, score persistence and rollback.")
    }

    static func position() throws {
        func test(_ hint: Sight.Hint, x: Double = 0.5, y: Double = 0.5, size: Double = 0.18,
                  turn: Double = 0, tilt: Double = 0, light: Double = 110) {
            var meter = Guidance()
            let r = Guidance.Reading(x:x,y:y,eyeSpan:size,tilt:tilt,turn:turn,brightness:light)
            let status = meter.update(r,multiple:false,time:0)
            precondition(status.hint == hint && status.visible)
            if hint == .optimal { precondition(status.quality == 1) }
            let blocked = meter.update(nil,multiple:true,time:0.04)
            precondition(blocked.hint == .multiple && blocked.quality == 0)
            let empty = meter.update(nil,multiple:false,time:0.08)
            precondition(empty.hint == .missing && empty.quality == 0)
        }
        test(.optimal); test(.left,x:0.12); test(.right,x:0.8)
        test(.up,y:0.8); test(.down,y:0.2); test(.closer,size:0.06); test(.back,size:0.35)
        test(.straight,turn:0.33); test(.level,tilt:0.4); test(.dim,light:28); test(.glare,light:247)
        var dark = Guidance()
        let night = dark.update(nil, multiple:false,time:0,scene:16)
        precondition(night.hint == .dim && night.lightLabel == "Light 6%" && !night.visible)
        var check = RestCheck()
        var base: Baseline?
        let r = Guidance.Reading(x:0.49,y:0.5,eyeSpan:0.16,tilt:0,turn:0,brightness:140)
        for i in 0...80 {
            base = check.add(r,opening:0.02,time:Double(i)/25,good:i != 29)
            if i < 80 { precondition(base == nil) }
        }
        guard let base else { fatalError("Expected baseline") }
        precondition(base.movement == 0.042 && base.brightness == 140 && base.span == 0.16)
        var tuned = Guidance(baseline:base)
        let adjust = tuned.update(.init(x:0.5,y:0.5,eyeSpan:0.16,tilt:0,turn:0,brightness:65),multiple:false,time:0)
        precondition(adjust.hint == .dim)
        var noisy = RestCheck()
        for i in 0...100 {
            let invalid = noisy.add(r,opening:i%2 == 0 ? 0.18 : 0.01,time:Double(i)/25,good:true)
            precondition(invalid == nil)
        }
        print("Passed low light without detection, personalized thresholds, interruptions and movement rejection.")
        print("Passed all position, tilt, light, distance, missing and multiple-person hints.")
    }

    static func corrections() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var m = CorrectionMemory(url:url)
        defer { m.clear() }
        let raw = "We really don't want anymore"
        let final = "We really don't walk anymore"
        m.learn(original:raw,displayed:raw,edited:final)
        precondition(m.count == 1 && m.apply(raw) == final)
        precondition(m.apply("We really don't want coffee") == "We really don't want coffee")
        precondition(m.apply("I don't want anymore.") == "I don't walk anymore.")
        let data = try String(contentsOf:url,encoding:.utf8)
        precondition(!data.contains("really") && !data.contains("anymore") && !data.contains("want"))
        m = CorrectionMemory(url:url)
        precondition(m.apply(raw) == final)
        m.learn(original:raw,displayed:final,edited:raw)
        precondition(m.count == 0 && m.apply(raw) == raw)
        for edit in [raw + " thanks", "new unrelated reply", "", "We really don't 123456 anymore", "We really don't a@b.com anymore"] {
            m.learn(original:raw,displayed:raw,edited:edit)
            precondition(m.count == 0)
        }
        let d = DraftOrigin(raw:raw,shown:raw,prefix:"Keep this. ")
        d.correction("Other draft. " + final,memory:&m)
        precondition(m.count == 0)
        d.correction("Keep this. " + final,memory:&m)
        precondition(m.apply(raw) == final)
        m.learn(original:"word",displayed:"word",edited:"world")
        precondition(m.apply("word") == "word")
        m.learn(original:"word",displayed:"word",edited:"world")
        precondition(m.apply("word") == "world")
        m.clear()
        precondition(!FileManager.default.fileExists(atPath:url.path))
        print("Passed correction learning, context isolation, reload, undo, privacy and reset.")
    }

    static func keys() throws {
        let name = "local.sotto.test.\(UUID().uuidString)"
        let prefs = UserDefaults(suiteName:name)!
        defer { prefs.removePersistentDomain(forName:name) }
        var keys = Bindings(store:prefs)
        for action in [KeyAction.handsFree,.review,.show] {
            let binding = BindingKey(code:UInt32(kVK_F8),mods:0,name:"F8")
            try keys.change(action,to:binding) { _ in true }
            precondition(Bindings(store:prefs)[action] == binding)
            try keys.change(action,to:action.initial) { _ in true }
            precondition(Bindings(store:prefs)[action] == KeyAction.empty)
        }
        let new = BindingKey(code:UInt32(kVK_ANSI_S),mods:UInt32(controlKey|shiftKey),name:"S")
        try keys.change(.dictate,to:new) { _ in true }
        precondition(Bindings(store:prefs)[.dictate] == new)
        do { try keys.change(.accept,to:new) { _ in true }; fatalError("Duplicate key accepted") }
        catch is ReadIssue {}
        do { try keys.change(.dictate,to:KeyAction.dictate.initial) { _ in false }; fatalError("Failed registration accepted") }
        catch is ReadIssue {}
        precondition(keys[.dictate] == new)
        try keys.change(.dictate,to:KeyAction.dictate.initial) { _ in true }
        precondition(Bindings(store:prefs)[.dictate] == KeyAction.dictate.initial)
        print("Passed shortcut persistence, duplicate, conflict rollback and reset checks.")
    }
}
