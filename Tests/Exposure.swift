import Foundation

/// Two synthetic lighting conditions plus a published video example. No live camera.
@main
struct ExposureTest {
    static func main() throws {
        for file in ["black","white","rest"] {
            let pipe = VideoPipeline(checking:true)
            var status = Sight()
            try pipe.play(URL(fileURLWithPath:".build/\(file).mp4")) { state in
                if let state { status = state }
                return pipe.measured == nil
            }
            print(file, status.hint.title, status.lightLabel, "completed", pipe.measured != nil, "crops",pipe.timeline.frames.count)
            precondition(pipe.timeline.frames.isEmpty)
            if file == "black" { precondition(status.hint == .dim && pipe.measured == nil) }
            if file == "white" { precondition(status.hint == .glare && pipe.measured == nil) }
            if file == "rest" && pipe.measured == nil { throw ReadIssue("Stationary test could not calibrate") }
        }
    }
}
