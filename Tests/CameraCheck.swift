import AVFoundation
import Foundation

// Opt-in hardware check. No prompt, pixel access, speech analysis or recording.
@main
final class CameraCheck: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "app.sotto.hardware")
    private var times: [Double] = []
    private let ready = DispatchSemaphore(value: 0)
    private var dimensions = ""
    static func main() {
        let check = CameraCheck()
        check.run()
    }
    func run() {
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera],
                                                      mediaType: .video, position: .unspecified).devices
        print("Built-in cameras:", devices.count)
        let auth = AVCaptureDevice.authorizationStatus(for:.video)
        guard auth == .authorized else {
            print("Camera access not granted. No prompt, no capture.")
            return
        }
        guard let device = devices.first, let input = try? AVCaptureDeviceInput(device: device) else { exit(1) }
        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        session.beginConfiguration()
        guard session.canAddInput(input) else { exit(2) }
        session.addInput(input)
        Optics.matchRate(device, session: session)
        guard session.canAddOutput(output) else { exit(3) }
        session.addOutput(output)
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.commitConfiguration()
        session.startRunning()
        _ = ready.wait(timeout: .now() + 3)
        session.stopRunning()
        output.setSampleBufferDelegate(nil, queue: nil)
        queue.sync {
            guard let start = times.first, let end = times.last, end > start else {
                print("No frames received")
                exit(4)
            }
            print("Video only, \(dimensions), \(times.count) timestamps, \(Int((Double(times.count-1)/(end-start)).rounded())) fps, stopped:", !session.isRunning)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if times.isEmpty, let format = CMSampleBufferGetFormatDescription(sampleBuffer) {
            let size = CMVideoFormatDescriptionGetDimensions(format)
            dimensions = "\(size.width)x\(size.height)"
        }
        times.append(CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds)
        if times.count == 31 { ready.signal() }
    }
}
