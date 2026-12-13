import Foundation

@main
struct Probe {
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        do {
            let decoder = Reader()
            defer { decoder.stopSync() }
            let load = try decoder.startSync()
            print("Device \(load.device ?? "?")  Load \(load.ms) ms")
            for path in CommandLine.arguments.dropFirst() {
                let pipe = VideoPipeline()
                let start = Date()
                var parts: [DraftPart] = []
                var peak = 0
                var failure: Error?
                func consume(_ chunks: [Segment]) throws {
                    for chunk in chunks {
                        let result = try decoder.readSync(chunk.pixels, final: true)
                        guard let choices = result.choices, !choices.isEmpty else { throw ReadIssue("No prediction") }
                        print("\(chunk.pixels.count / Timeline.bytes) crops → \(result.ms) ms → \(choices.joined(separator: " | "))")
                        parts.append(DraftPart(choices: choices, overlap: chunk.overlap))
                    }
                }
                try pipe.play(URL(fileURLWithPath: path)) { _ in
                    peak = max(peak, pipe.timeline.frames.count)
                    do { try consume(pipe.drain()) } catch { failure = error; return false }
                    return true
                }
                if let failure { throw failure }
                try consume(pipe.finish())
                let clip = pipe.timeline
                print(String(format: "%@ %.2fs   tracked %d / %d   total %.2fs, %d sections, peak %d crops, skipped %@",
                             path, clip.elapsed, clip.tracked, clip.seen, -start.timeIntervalSinceNow, parts.count, peak, String(clip.skipped)))
                print(DraftPart.join(parts))
            }
        } catch {
            print("FAIL \(error.localizedDescription)")
            exit(1)
        }
    }
}
