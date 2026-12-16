import Foundation

@main
struct Pairs {
    static func main() throws {
        func clip(_ i: Int, _ count: Int = 35, overlap: Bool = false) -> Segment {
            Segment(pixels: Data(repeating:UInt8(i),count:Timeline.bytes * count),overlap:overlap)
        }
        let raw = "Meet me at the pack"
        let corrected = "Meet me at the park"
        var take = VisualTake()
        take.append(clip(1),prediction:raw)
        func edit(_ input: String) -> Phrase? { take.label(raw:raw,shown:raw,edited:input) }
        precondition(edit(corrected)?.text == "meet me at the park")
        precondition(edit(raw) == nil && edit(raw + "!") == nil)
        precondition(edit("Meet me at the 1234") == nil)
        precondition(edit("Meet me at the a@b.com") == nil)
        precondition(edit("Totally different text") == nil)
        precondition(edit(raw + " later") == nil)
        precondition(edit("Meet me at pack") != nil)
        precondition(take.label(raw:raw,shown:corrected,edited:corrected) == nil)
        precondition(take.label(raw:raw,shown:corrected,edited:raw) == nil)
        var longTake = VisualTake()
        longTake.append(clip(2,176),prediction:raw)
        precondition(longTake.label(raw:raw,shown:raw,edited:corrected) == nil)
        take.append(clip(3),prediction:"We can wait")
        let whole = raw + " We can wait"
        let changed = raw + " We can walk"
        let matched = take.label(raw:whole,shown:whole,edited:changed)
        precondition(matched?.text == "we can walk" && matched?.pixels.first == 3)
        precondition(take.label(raw:whole,shown:whole,edited:corrected+" We can walk") == nil)
        take.append(clip(4,overlap:true),prediction:"wait here")
        precondition(take.label(raw:whole+" here",shown:whole+" here",edited:changed+" here") == nil)
        var batch = VisualBatch()
        let id = UUID()
        batch.update(id,matched,at:0)
        batch.update(id,nil,at:1)
        precondition(batch.items.isEmpty)
        batch.update(id,matched,at:2)
        batch.update(UUID(),matched,at:3)
        precondition(batch.items.count == 1)
        batch.expire(at:3604)
        precondition(batch.items.isEmpty)
        let words = ["park","school","shop","beach","office","station"]
        for (i,word) in words.enumerated() {
            var one = VisualTake()
            one.append(clip(i),prediction:raw)
            let label = one.label(raw:raw,shown:raw,edited:"Meet me at the " + word)
            batch.update(one.id,label,at:Double(i))
        }
        let six = batch.take(at:10)!
        precondition(six.count == 6 && batch.items.isEmpty)
        print("Pair alignment, edit filters, expiry, deduplication and six-sample batching passed.")
        guard CommandLine.arguments.contains("--gpu") else { return }
        guard ProcessInfo.processInfo.environment["HOME"]?.hasSuffix("/isolated-training-home") == true else { exit(10) }
        signal(SIGPIPE, SIG_IGN)
        let reader = Reader()
        let device = try reader.startSync()
        precondition(device.personal == false)
        reader.personalize(six,corrections:true) { result in
            guard case let .success(reply) = result, let report = reply.report, report.words == 10 else {
                print(result); exit(9)
            }
            print("Swift to GPU correction update:",device.device ?? "?",report)
            reader.stopSync()
            exit(0)
        }
        dispatchMain()
    }
}
