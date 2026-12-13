import AVFoundation
import Foundation

/// Camera and file input share the same serial analysis queue and decoder.
final class Capture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "app.sotto.vision", qos: .userInitiated)
    private let capture = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let access = NSLock()
    private var closed = false
    private var stopped: Bool { access.withLock { closed } }
    private let pipeline: VideoPipeline
    private let calibration: Bool
    private let checking: Bool
    var measured: ((Baseline) -> Void)?
    private var started = 0.0

    init(calibration: Bool = false, checking: Bool = false, baseline: Baseline? = nil) {
        self.checking = checking
        self.calibration = calibration
        pipeline = VideoPipeline(splitEnabled: !calibration, checking:checking, baseline:baseline)
        super.init()
    }
    private var running = false
    private var lastFrame = 0.0
    private var lastActive: Double?
    private var firstActive: Double?


    var update: ((Sight) -> Void)?
    var previewText: ((Data) -> Void)?
    var segment: ((Segment) -> Void)?
    var done: ((Result<Bool, Error>) -> Void)?

    private func advance(_ sight: Sight?) {
        if let sight { update?(sight) }
        for item in pipeline.drain() { segment?(item) }
        if !calibration, let clip = pipeline.partial() { previewText?(clip) }
    }

    private func flush() {
        do {
            for item in try pipeline.finish() { segment?(item) }
            done?(.success(pipeline.timeline.skipped || pipeline.unreliable))
        } catch {
            done?(.failure(error))
        }
    }

    func example(_ sample: Sample) {
        queue.async {
            do {
                try self.pipeline.play(sample.url, realtime: true) { [weak self] sight in
                    guard let self, !self.stopped else { return false }
                    self.advance(sight)
                    return true
                }
                if !self.stopped { self.flush() }
            } catch {
                self.done?(.failure(error))
            }
        }
    }

    func open() {
        let handle: (Bool) -> Void = { [weak self] allowed in
            guard let self else { return }
            self.queue.async {
                guard !self.stopped else { return }
                if allowed { self.configure() }
                else { self.done?(.failure(ReadIssue("Camera access is off. Allow Sotto in Privacy & Security → Camera."))) }
            }
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: handle(true)
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video, completionHandler: handle)
        default: handle(false)
        }
    }

    private func configure() {
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera],
                                                      mediaType: .video, position: .unspecified).devices
        guard let device = devices.first, let input = try? AVCaptureDeviceInput(device: device),
              capture.canAddInput(input) else {
            done?(.failure(ReadIssue("Can't open the built-in camera. Close other camera apps and try again.")))
            return
        }
        capture.beginConfiguration()
        capture.addInput(input)
        Optics.matchRate(device, session: capture)
        guard capture.canAddOutput(output) else {
            capture.commitConfiguration()
            done?(.failure(ReadIssue("Can't receive camera frames.")))
            return
        }
        capture.addOutput(output)
        output.videoSettings = VideoPipeline.format
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        capture.commitConfiguration()
        guard !stopped else { return }
        capture.startRunning()
        guard capture.isRunning else {
            done?(.failure(ReadIssue("Camera unavailable. Try reconnecting after other apps close.")))
            return
        }
        running = true
        lastFrame = ProcessInfo.processInfo.systemUptime
        started = lastFrame
        queue.asyncAfter(deadline: .now() + (calibration ? 6.96 : Timeline.seconds)) { [weak self] in self?.finish() }
        watchdog()
    }

    private func watchdog() {
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.running && !self.stopped else { return }
            if ProcessInfo.processInfo.systemUptime - self.lastFrame > 4 {
                self.finish()
            } else { self.watchdog() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard running && !stopped else { return }
        lastFrame = ProcessInfo.processInfo.systemUptime
        advance(pipeline.frame(sampleBuffer))
        if let result = pipeline.measured {
            shutdown()
            measured?(result)
            return
        }
        let elapsed = pipeline.timeline.elapsed
        if calibration && pipeline.timeline.motion > 0.065 {
            if firstActive == nil { firstActive = elapsed }
            lastActive = elapsed
        }
        if pipeline.timeline.complete || lastFrame - started >= Timeline.seconds ||
            (calibration && (elapsed >= 6.96 ||
             (elapsed - (lastActive ?? elapsed) > 0.83 && (lastActive ?? 0) - (firstActive ?? 0) > 0.36))) {
            finish()
        }
    }

    func end() { queue.async { self.finish() } }

    private func finish() {
        guard running, !stopped else { return }
        running = false
        if checking { done?(.failure(ReadIssue("Calibration incomplete. Try again in steady front light."))) }
        else { flush() }
        shutdown()
    }

    func cancel() {
        access.withLock { closed = true }
        queue.async { self.shutdown() }
    }

    private func shutdown() {
        running = false
        output.setSampleBufferDelegate(nil, queue: nil)
        if capture.isRunning { capture.stopRunning() }
        pipeline.reset()
    }
}
