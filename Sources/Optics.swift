import AVFoundation

enum Optics {
    // Called while the session is being configured and after adding the camera.
    // The Mac may otherwise stretch exposures to 1/15 or 1/20 second indoors.
    static func matchRate(_ device: AVCaptureDevice, session: AVCaptureSession) {
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        let supports25 = device.activeFormat.videoSupportedFrameRateRanges.contains {
            $0.minFrameRate <= 25 && $0.maxFrameRate >= 25
        }
        guard supports25 else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            let interval = CMTime(value: 1, timescale: 25)
            device.activeVideoMinFrameDuration = interval
            device.activeVideoMaxFrameDuration = interval
        } catch {
            // Timeline still resamples variable-rate inputs using presentation timestamps.
        }
    }
}
