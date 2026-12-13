import SwiftUI

struct ShortcutSettings: View {
    @ObservedObject var model: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(KeyAction.allCases, id: \.self) { action in
                HStack {
                    Text(action.rawValue).fontWeight(.medium)
                    Spacer()
                    Button {
                        model.shortcutError = ""
                        model.recordingKey = model.recordingKey == action ? nil : action
                    } label: {
                        Text(model.recordingKey == action ? "Press keys…" : model.keys[action].label)
                            .frame(minWidth: 94, minHeight: 26)
                            .foregroundStyle(model.recordingKey == action ? .black : .white)
                            .background(model.recordingKey == action ? Color.lilac : Color.white.opacity(0.11),
                                        in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain).help("Change \(action.rawValue)")
                    Button {
                        do { try model.assign(action, key: action.initial) }
                        catch { model.shortcutError = error.localizedDescription }
                    } label: { Image(systemName: "arrow.counterclockwise").frame(width: 22, height: 22) }
                        .buttonStyle(.plain).help("Reset \(action.rawValue)").accessibilityLabel("Reset \(action.rawValue)")
                }
            }
            if !model.shortcutError.isEmpty {
                Text(model.shortcutError).foregroundStyle(.orange)
            } else if model.recordingKey != nil {
                Text("Press a combination or function key. Esc cancels.").foregroundStyle(Color.lilac)
            } else if !model.shortcutActive {
                Text("Dictation shortcut unavailable. Choose another combination.").foregroundStyle(.orange)
            } else {
                Text("Click a shortcut to change it. Only Dictate works across apps.").foregroundStyle(Color.ash)
            }
            Toggle("Always tap to start and stop", isOn: $model.toggleOnly).toggleStyle(.switch).controlSize(.small)
            Text(model.toggleOnly ? "Tap your shortcut again when you’re done." :
                    "Tap once to start, again to finish. Or hold to dictate and release to finish.")
                .foregroundStyle(Color.ash)
        }.onDisappear { model.recordingKey = nil; model.shortcutError = "" }
    }
}
