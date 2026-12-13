import SwiftUI
import AVFoundation

struct CapsuleButton: ButtonStyle {
    var primary = false
    var dense = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: dense ? 12 : 14, weight: .semibold))
            .padding(.horizontal, dense ? 12 : 21).frame(height: dense ? 31 : 43)
            .foregroundStyle(primary ? Color(white: 0.085) : .white)
            .background(primary ? Color.lilac : Color.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(primary ? Color.clear : Color.line))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.46)
    }
}

struct Tracking: View {
    @ObservedObject var model: Session
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(model.isRecording ? model.sight.tint : .ash)
                .frame(width: 7, height: 7)
            Text(model.recordingLabel).font(.system(size: 12, weight: .medium))
        }
    }
}

struct KeyLabel: View {
    let value: String
    init(_ value: String) { self.value = value }
    var body: some View {
        Text(value).font(.system(size: 11, weight: .medium)).foregroundStyle(Color(white: 0.88))
            .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 20)
            .background(Color.white.opacity(0.067), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.line))
    }
}

