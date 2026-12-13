import SwiftUI
import AVFoundation

extension Sight {
    var tint: Color { !visible ? .ash : hint == .optimal ? .active : .orange }
}

struct PositionMeter: View {
    let status: Sight
    var compact = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        let count = compact ? 30 : 42
        HStack(spacing: compact ? 3 : 4) {
            ForEach(0..<count, id: \.self) { i in
                let lit = Double(i) < (status.quality * Double(count)).rounded()
                RoundedRectangle(cornerRadius: compact ? 2 : 3)
                    .fill(lit ? (status.hint == .optimal ? Color.active : Color.lilac) : Color.white.opacity(0.13))
                    .opacity(lit ? 0.65 + 0.35 * Double(i) / Double(count) : 1)
                    .frame(height: compact ? 6 : 24)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: status.quality)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position")
        .accessibilityValue(status.hint.title)
    }
}

struct PositionView: View {
    @ObservedObject var model: Session
    private var status: Sight { model.sight }
    private var title: String {
        if model.phase == .processing { return "Finishing draft…" }
        if model.phase == .opening { return model.recordingLabel }
        if model.checking && status.hint == .optimal { return "Hold still" }
        if model.isRecording { return model.example ? "Reading example" : status.hint.title }
        if model.fitting { return "Tuning your reader" }
        if model.calibrating { return model.summary.isEmpty ? "Practice phrase" : "Setup complete" }
        if model.showingExample { return "Example complete" }
        if model.phase == .review { return "Draft ready" }
        return model.loaded ? "Ready to dictate" : model.fault.isEmpty ? "Preparing reader…" : "Reader unavailable"
    }
    private var hint: String {
        if model.calibrating && model.summary.isEmpty && !model.fitting { return "“\(model.prompt)”" }
        if model.isRecording {
            if model.example { return "Reading a muted video on this Mac." }
            if status.hint == .dim { return "Turn on a light in front of you, away from the screen." }
            if status.hint == .glare { return "Move out of direct light or soften it." }
            if model.checking && status.hint == .optimal { return "Relax your mouth for two seconds. Only measurements are saved." }
            if status.hint == .multiple { return "Tracking pauses while more than one person is visible." }
            if status.hint == .optimal { return "Mouth your words. Take as many pauses as you need." }
            if status.hint == .missing { return "Sit in front of your Mac with light facing you." }
            return "The meter shows how clearly the camera can see you."
        }
        if model.phase == .review { return "Review your words below, or start another take." }
        if model.phase == .processing || model.fitting { return "The camera is off." }
        return "Start dictation to check your position. No camera preview."
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 7) {
                    Circle().fill(model.isRecording && !model.example ? Color.active : Color.ash).frame(width: 7,height: 7)
                    Text(model.isRecording && !model.example ? "Camera on" : "Camera off")
                }
                Spacer()
                if model.isRecording && !model.example {
                    if model.checking {
                        Text("Calibrating · " + String(Int(status.progress*100)) + "%").monospacedDigit()
                    } else {
                    Text(status.clock).monospacedDigit().foregroundStyle(status.elapsed >= 110 ? Color.orange : Color.white)
                    if !model.calibrating { Text("/ 2:00").foregroundStyle(Color.ash) }
                    }
                } else {
                    Image(systemName: "mic.slash.fill")
                    Text("No audio")
                }
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(Color(white: 0.82))
            Spacer()
            HStack(spacing: 10) {
                if model.phase == .recording && !model.example {
                    Image(systemName: status.hint.symbol).foregroundStyle(status.tint)
                }
                Text(title)
            }.font(.system(size: 26, weight: .semibold, design: .rounded))
            Group {
                if !model.notice.isEmpty {
                    HStack {
                        Text(model.notice).foregroundStyle(model.notice.hasPrefix("Calibration saved") ? Color.active : .orange)
                        if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                            Button("Settings") {
                                NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                            }.buttonStyle(.link)
                        }
                    }
                } else {
                    Text(hint).foregroundStyle(model.calibrating ? Color.white : .ash)
                }
            }.font(.system(size: model.calibrating ? 17 : 14, weight: .medium))
                .multilineTextAlignment(.center).frame(height: 39)
            PositionMeter(status: status).frame(width: 414).padding(.vertical, 10)
            HStack(spacing: 25) {
                factor("Alignment", status.alignment)
                factor("Distance", status.distance)
                factor(status.lightLabel, status.light).help("Relative camera brightness, from black to white. Not ambient lux.")
            }.padding(.top, 9)
            Spacer()
        }.padding(.horizontal, 21).padding(.vertical, 17)
        .frame(height: 196)
    }

    private func factor(_ title: String, _ score: Double) -> some View {
        let good = score >= 0.72
        let measured = status.visible || (title == status.lightLabel && status.brightness != nil)
        return HStack(spacing: 5) {
            Image(systemName: !measured ? "minus.circle" : good ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(!measured ? Color.ash : good ? Color.active : Color.orange)
            Text(title)
        }.font(.system(size: 13,weight:.medium)).foregroundStyle(Color(white: 0.8))
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityValue(!measured ? "Waiting" : good ? "Good" : "Adjust")
    }
}

struct ReadingsMenu: View {
    @ObservedObject var model: Session
    var body: some View {
        if model.hasReadings {
            Menu("Other readings") {
                ForEach(model.parts.indices, id: \.self) { i in
                    if model.parts.count == 1 { choices(i) }
                    else {
                        Menu("\(i+1). \(String(model.parts[i].choices[model.parts[i].selected].prefix(45)))") {
                            choices(i)
                        }
                    }
                }
            }.fixedSize().menuStyle(.borderlessButton)
        }
    }
    private func choices(_ index: Int) -> some View {
        ForEach(model.parts[index].choices, id: \.self) { value in
            Button(value) { model.choose(value, in: index) }
        }
    }
}
