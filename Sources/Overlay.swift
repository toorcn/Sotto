import SwiftUI

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

struct Overlay: View {
    @ObservedObject var model: Session
    @FocusState private var editing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Mark()
                if model.phase == .review {
                    Text(model.target?.name ?? "Draft").font(.headline)
                } else {
                    Tracking(model: model)
                }
                Spacer()
                if model.isRecording {
                    Text(model.sight.clock).monospacedDigit()
                        .foregroundStyle(Color.ash).font(.system(size: 12))
                    if model.phase == .recording {
                        Button { model.stop() } label: {
                            Image(systemName: "stop.fill").font(.system(size: 11)).frame(width:23,height:23)
                                .background(Color.lilac, in: Circle()).foregroundStyle(Color.black)
                        }.buttonStyle(.plain).help("Finish")
                    }
                }
                Button { model.dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.ash).frame(width: 22,height: 23).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Dismiss")
            }
            if model.phase == .review {
                TextField("Review the text",text: $model.text,axis:.vertical)
                    .font(.system(size: 17)).textFieldStyle(.plain).lineLimit(1...4).focused($editing)

                    .onAppear { DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { editing = true } }
                if !model.notice.isEmpty { Text(model.notice).font(.caption).foregroundStyle(Color.ash) }
                HStack(spacing: 9) {
                    if !model.hasAccess {
                        Button("Allow paste…") { Destination.requestAccess() }.buttonStyle(.link)
                    } else { ReadingsMenu(model: model) }
                    Spacer()
                    if model.target?.canInsert == true {
                        Button("Copy") { model.copy() }.buttonStyle(CapsuleButton(dense: true))
                    }
                    Button { model.commit() } label: {
                        Text((model.target?.canInsert == true ? "Insert  " : "Copy  ") + model.keys[.accept].label)
                    }.buttonStyle(CapsuleButton(primary:true, dense:true))
                        .disabled(model.text.isEmpty)
                }
            } else if !model.notice.isEmpty {
                Text(model.notice).font(.callout).foregroundStyle(.orange).lineLimit(2)
            } else {
                if model.isRecording { PositionMeter(status: model.sight, compact: true) }
                Text(model.live.isEmpty ? (model.phase == .processing ? "Finishing draft…" : "Waiting for words…") : model.live)
                    .font(.system(size: 15, weight: .medium)).lineLimit(2).truncationMode(.head)
                    .foregroundStyle(model.live.isEmpty ? Color.ash : Color.lilac)
            }
        }.padding(.horizontal, 18).padding(.vertical, 14)
            .frame(width: model.phase == .review ? 475 : 425)
            .background(Color.surface.opacity(0.98), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Color.white.opacity(0.17)))
            .padding(6).preferredColorScheme(.dark)
    }
}
