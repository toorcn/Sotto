import AVFoundation
import Foundation

final class VideoPipeline {
    static let format = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
    private let tracker = FaceTracker()
    private let cropper = MouthCropper()
    private(set) var timeline: Timeline
    private var meter = Guidance()
    private var lastUpdate = -Double.infinity
    private var multiple = false

    private var rest = RestCheck()
    private let checking: Bool
    private(set) var measured: Baseline?
    private(set) var unreliable = false

    init(splitEnabled: Bool = true, checking: Bool = false, baseline: Baseline? = nil) {
        self.checking = checking
        timeline = Timeline(splitEnabled: splitEnabled)
        if !checking {
            meter = Guidance(baseline:baseline)
            timeline.movementThreshold = baseline?.movement ?? 0.052
        }
    }

    @discardableResult
    func frame(_ sample: CMSampleBuffer) -> Sight? {
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let face = tracker.detect(buffer)
        var mouth: MouthFrame?
        var reading: Guidance.Reading?
        if tracker.multiple && !multiple { timeline.interrupt() }
        multiple = tracker.multiple
        var scene: Double?
        if CVPixelBufferGetPlaneCount(buffer) >= 1,
           CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess {
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            if let address = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) {
                if let face {
                    let crop = cropper.crop(luma: address.assumingMemoryBound(to: UInt8.self),
                                            width: w, height: h, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(buffer, 0),
                                            points: face.points)
                    // Estimate exposure on the central part of the aligned crop, without constructing a preview.
                    var sum = 0
                    for y in stride(from: 34, to: 62, by: 2) {
                        for x in stride(from: 30, to: 66, by: 2) { sum += Int(crop[y * 96 + x]) }
                    }
                    let eyes = (face.points[0] + face.points[1]) * 0.5
                    let span = face.points[1] - face.points[0]
                    let length = max(1, hypot(span.x, span.y))
                    let axis = face.points[2] - eyes
                    reading = Guidance.Reading(
                        x: eyes.x / Double(w), y: (eyes.y + face.points[3].y) * 0.5 / Double(h),
                        eyeSpan: length / Double(min(w,h)), tilt: abs(atan2(span.y,span.x)),
                        turn: abs(axis.x * span.x + axis.y * span.y) / (length * length),
                        brightness: Double(sum) / 252)
                    mouth = MouthFrame(time: t, opening: face.openness, spread: face.spread, pixels: crop)
                } else {
                    cropper.reset()
                    // Central image luminance remains measurable even if tracking fails in the dark.
                    let strideY = CVPixelBufferGetBytesPerRowOfPlane(buffer,0)
                    let luma = address.assumingMemoryBound(to:UInt8.self)
                    var sum = 0, count = 0
                    for y in stride(from:h/4,to:h*3/4,by:max(1,h/40)) {
                        for x in stride(from:w/4,to:w*3/4,by:max(1,w/40)) {
                            sum += Int(luma[y*strideY+x]); count += 1
                        }
                    }
                    scene = Double(sum)/Double(max(count,1))
                }
            }
        } else {
            cropper.reset()
        }
        var status = meter.update(reading, multiple: multiple, time: t, scene: scene)
        if checking {
            measured = rest.add(reading, opening:mouth?.opening ?? 1, time:t,
                                good:status.hint == .optimal && status.quality >= 0.76)
            status.progress = rest.progress
            timeline.push(nil, at:t)
        } else {
            if let luma = reading?.brightness, luma < 28 || luma > 242 {
                mouth = nil
                unreliable = true
            }
            timeline.push(mouth, at:t)
        }
        guard t - lastUpdate >= 0.095 else { return nil }
        lastUpdate = t
        status.elapsed = timeline.elapsed
        return status
    }

    func reset() {
        timeline = Timeline(splitEnabled: timeline.splitEnabled)
        cropper.reset()
        meter = Guidance()
        multiple = false
        lastUpdate = -.infinity
    }

    func partial() -> Data? { multiple ? nil : timeline.partial() }
    func drain() -> [Segment] { timeline.drain() }
    func finish() throws -> [Segment] { try timeline.finish() }

    // Used by both the app's example and the command-line verification path.
    // Select the video track explicitly. No audio track is decoded or played.
    func play(_ url: URL, realtime: Bool = false, tick: ((Sight?) -> Bool)? = nil) throws {
        let asset = AVURLAsset(url: url)
        let semaphore = DispatchSemaphore(value: 0)
        var track: AVAssetTrack?
        Task.detached {
            track = try? await asset.loadTracks(withMediaType: .video).first
            semaphore.signal()
        }
        guard semaphore.wait(timeout: .now() + 8) == .success, let track else {
            throw ReadIssue("Couldn't open the video track.")
        }
        let reader = try AVAssetReader(asset: asset)
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: Self.format)
        guard reader.canAdd(out) else { throw ReadIssue("Use a video readable by QuickTime.") }
        out.alwaysCopiesSampleData = false
        reader.add(out)
        guard reader.startReading() else { throw ReadIssue("Couldn’t start playback.") }
        let clock = ProcessInfo.processInfo.systemUptime
        while let sample = out.copyNextSampleBuffer() {
            let view = autoreleasepool { frame(sample) }
            if realtime {
                let delay = timeline.elapsed - (ProcessInfo.processInfo.systemUptime - clock)
                if delay > 0 { Thread.sleep(forTimeInterval: min(delay, 0.1)) }
            }
            if tick?(view) == false || timeline.complete {
                reader.cancelReading()
                return
            }
        }
        if let error = reader.error { throw error }
    }
}
