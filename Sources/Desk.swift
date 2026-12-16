import SwiftUI
import AVFoundation

struct Desktop: View {
    @ObservedObject var model: Session
    @State private var settings = false
    @FocusState private var editing: Bool
    private var resting: Bool { !model.calibrating && !model.busy }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Mark()
                Text("Sotto").font(.system(size: 22, weight: .semibold, design: .rounded))
                Spacer()
                if model.calibrating && !model.fitting && model.summary.isEmpty {
                    Button("Exit calibration") { model.cancelTuning() }.buttonStyle(.plain).foregroundStyle(Color.ash)
                } else if resting && model.loaded {
                    Label("On this Mac", systemImage: "lock.fill").font(.caption).foregroundStyle(Color.ash)
                    Button {
                        model.hasAccess = AXIsProcessTrusted()
                        settings.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3").frame(width: 34,height: 34)
                            .background(.white.opacity(0.06),in:Circle())
                    }.buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
                        .popover(isPresented: $settings,arrowEdge:.bottom) {
                            ScrollView {
                                Preferences(model:model) { settings = false }
                            }.frame(width:364,height:min(436,(NSScreen.main?.visibleFrame.height ?? 740)-150))
                                .preferredColorScheme(.dark)
                        }
                }
            }.frame(height:36).padding(.bottom,14)
            VStack(spacing:14) {
                if model.needsDownload {
                    Text("Set up silent dictation").font(.title.bold())
                    Text("Download the English reader from Hugging Face once. After setup, Sotto works offline.")
                        .frame(width: 365).multilineTextAlignment(.center)
                    if !model.setupError.isEmpty {
                        Text(model.setupError).foregroundStyle(.orange).lineLimit(3).padding(.horizontal)
                    }
                    primary(model.setupError.isEmpty ? "Download models · 1.2 GB" : "Retry download") {
                        model.boot(download:true)
                    }
                    Text("For noncommercial research only").foregroundStyle(Color.ash)
                } else if !model.setupStatus.isEmpty {
                    ProgressView().controlSize(.small)
                    Text(model.setupStatus)
                    Text("Keep Sotto open while setup finishes.").foregroundStyle(Color.ash)
                } else if !model.fault.isEmpty {
                    Text("Reader unavailable").font(.title2.bold())
                    Text(model.fault).foregroundStyle(Color.ash)
                    primary("Try again") { model.boot() }
                } else if model.calibrating {
                    practice
                } else if model.busy {
                    recording
                } else if !model.text.isEmpty {
                    draft
                } else {
                    welcome
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(RadialGradient(colors:[Color.lilac.opacity(0.095),.black.opacity(0.14)],
                    center:.top, startRadius:8,endRadius:340),in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.line))
        }
        .padding(.horizontal,20).padding(.top,7).padding(.bottom,20)
        .frame(width:596,height:441)
        .background(Color.surface).preferredColorScheme(.dark)
        .onChange(of:model.busy) { _,active in if active { editing = false } }
        .onChange(of:model.text) { _,_ in model.copied = false }
    }

    private func primary(_ title: String, _ icon: String? = nil, run: @escaping () -> Void) -> some View {
        Button(action:run) {
            HStack(spacing:8) {
                if let icon { Image(systemName:icon) }
                Text(title)
            }
        }.buttonStyle(CapsuleButton(primary:true))
    }

    @ViewBuilder private var notice: some View {
        if !model.notice.isEmpty {
            Text(model.notice).font(.callout).multilineTextAlignment(.center).foregroundStyle(Color.ash)
                .padding(.horizontal,16)
            if AVCaptureDevice.authorizationStatus(for:.video) == .denied {
                Button("Camera settings") {
                    NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                }.buttonStyle(.link)
            }
        }
    }

    @ViewBuilder private var welcome: some View {
        if !model.loaded {
            ProgressView().controlSize(.small)
            Text("Preparing Sotto…").foregroundStyle(Color.ash)
        } else {
            Text("Dictate silently").font(.system(size:30,weight:.semibold,design:.rounded))
            if model.notice.isEmpty {
                Text("Look at your Mac and mouth the words.").foregroundStyle(Color.ash)
            } else { notice }
            primary("Start dictation","record.circle") { model.start() }.padding(.top,10)
            if model.shortcutActive {
                HStack(spacing:5) {
                    Text(model.toggleOnly ? "Or tap" : "Or hold")
                    KeyLabel(model.keys[.dictate].label)
                }.font(.callout).foregroundStyle(Color.ash)
            } else { Text("Shortcut unavailable. Choose another in Settings.").foregroundStyle(.orange) }
            Button(model.history.rounds == 0 ? "Calibrate" : "Practice again") {
                model.beginCalibration()
            }.buttonStyle(.plain).foregroundStyle(Color.lilac).padding(.top,15).disabled(model.visualTraining)
        }
    }

    @ViewBuilder private var recording: some View {
        if model.phase == .processing {
            ProgressView().controlSize(.small)
            Text("Finishing draft…")
        } else {
            PositionView(model:model)
            if !model.live.isEmpty && !model.checking {
                Text(model.live).font(.title3).lineLimit(2).truncationMode(.head)
                    .padding(.horizontal,18).foregroundStyle(Color.lilac)
            }
        }
        HStack(spacing:20) {
            if !model.example && !model.checking && model.phase == .recording {
                primary("Finish","stop.fill") { model.stop() }
            }
            Button("Cancel") { model.dismiss() }.buttonStyle(.plain).foregroundStyle(Color.ash)
        }
    }

    private var draft: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text(model.showingExample ? "Example" : "Draft").font(.headline)
                Spacer()
                ReadingsMenu(model:model)
                Menu {
                    Button(model.showingExample ? "Close example" : "Clear draft") { model.clear() }
                } label: { Image(systemName:"ellipsis.circle").font(.title3) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Draft options")
            }
            TextEditor(text:$model.text).font(.system(size:21)).focused($editing)
                .scrollContentBackground(.hidden)
            notice
            HStack {
                Button(model.showingExample ? "Start dictation" : "Continue dictating") { model.start() }
                    .buttonStyle(.plain).foregroundStyle(Color.lilac)
                Spacer()
                primary(model.copied ? "Copied" : "Copy",model.copied ? "checkmark" : "doc.on.doc") { model.copy() }
            }
        }.padding(22)
    }

    @ViewBuilder private var practice: some View {
        if model.fitting {
            ProgressView().controlSize(.small)
            Text("Checking your reader…").font(.headline)
            Text("The camera is off. This can take a minute.").foregroundStyle(Color.ash)
        } else if !model.summary.isEmpty {
            Text(model.summary).font(.title2.bold()).multilineTextAlignment(.center).padding(.horizontal)
            if model.history.words > 0 && model.hasReport {
                Text(model.history.result).font(.system(size:38,weight:.semibold,design:.rounded)).foregroundStyle(Color.active)
                Text("Word accuracy on three separate test phrases").foregroundStyle(Color.ash)
                Text("\(model.history.words) words · \(model.history.after) errors after calibration").font(.callout)
            }
            primary("Done") { model.cancelTuning() }
        } else if model.introducing {
            Text("Calibrate your reader").font(.title.bold())
            Text("Mouth ten short phrases. See which words Sotto gets right after each one.")
                .frame(width:360).multilineTextAlignment(.center).foregroundStyle(Color.ash)
            if model.history.rounds > 0 {
                Text("Last test · \(model.history.result)").foregroundStyle(Color.lilac)
            }
            primary(model.reference == nil ? "Check position" : "Start first phrase") { model.startCalibration() }
            Text("No recordings saved. Scores stay on your Mac.").font(.callout).foregroundStyle(Color.ash)
        } else {
            let index = model.samples.count
            Text("Phrase \(index+1) of 10").font(.callout.weight(.medium)).foregroundStyle(Color.ash)
            ProgressView(value:Double(index + (model.score == nil ? 0 : 1)),total:10)
                .frame(width:235).tint(.lilac)
            if let score = model.score {
                Text("\(score.percent)% word accuracy").font(.title2.bold())
                HStack(spacing:6) {
                    ForEach(Array(model.prompt.split(separator:" ").enumerated()),id:\.offset) { i,word in
                        Text(String(word)).foregroundStyle(score.matched.contains(i) ? Color.active : .orange)
                    }
                }.font(.system(size:21,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text("Sotto read “\(score.heard.isEmpty ? "No words" : score.heard)”").lineLimit(2)
                    .multilineTextAlignment(.center).padding(.horizontal)
                Text("\(score.matched.count) of \(score.words) matched" + (score.extra > 0 ? " · \(score.extra) extra" : ""))
                    .foregroundStyle(Color.ash)
                HStack(spacing:22) {
                    Button("Retry") { model.redoSample() }.buttonStyle(.plain)
                    primary(index == 9 ? "Train and check" : "Next phrase") {
                        model.nextPhrase()
                    }
                }
            } else if model.phase == .processing {
                ProgressView().controlSize(.small)
                Text("Checking words…")
            } else {
                Text(model.prompt).font(.system(size:26,weight:.semibold,design:.rounded))
                    .multilineTextAlignment(.center).padding(.horizontal)
                if model.isRecording {
                    Tracking(model:model)
                    PositionMeter(status:model.sight,compact:true).frame(width:270)
                    Text("Mouth the phrase, then pause.").foregroundStyle(Color.ash)
                    if model.phase == .recording { primary("Finish phrase") { model.stop() } }
                } else {
                    notice
                    primary(model.notice.isEmpty ? "Start phrase" : "Try again") { model.start() }
                }
            }
        }
    }
}

struct Preferences: View {
    @ObservedObject var model: Session
    let close: () -> Void
    @State private var confirmDelete = false
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Settings").font(.title3.bold())
            DisclosureGroup("Shortcuts") { ShortcutSettings(model:model).padding(.top,10) }
            Divider()
            DisclosureGroup("Text insertion") {
                VStack(alignment:.leading,spacing:9) {
                    Toggle("Insert automatically",isOn:$model.autoInsert).toggleStyle(.switch)
                        .controlSize(.small).disabled(!model.hasAccess)
                    if !model.hasAccess {
                        Button("Allow insertion…") { Destination.requestAccess() }
                    }
                    Text("Shortcut dictation inserts at the cursor. Some apps use a temporary clipboard paste. Messages are never sent.").foregroundStyle(Color.ash)
                }.padding(.top,9)
            }
            Divider()
            DisclosureGroup("Correction learning") {
                VStack(alignment:.leading,spacing:9) {
                    Toggle("Learn from edits",isOn:$model.learnEdits).toggleStyle(.switch).controlSize(.small).disabled(model.visualTraining)
                    Text("Learns word replacements when you copy, continue or insert. For 30 seconds after insertion, Sotto checks only the confirmed draft in supported fields.").foregroundStyle(Color.ash)
                    if model.learnEdits {
                        Toggle("Adapt the visual reader",isOn:$model.visualLearning).toggleStyle(.switch).controlSize(.small).disabled(model.visualTraining)
                        if model.visualLearning {
                            Text(model.visualTraining ? "Testing a visual update…" : "\(model.visualCount) of 6 distinct corrections ready")
                                .fontWeight(.medium).foregroundStyle(Color.lilac)
                            Text("Short corrected clips stay in memory for up to one hour. Four train the reader and two check it. Quitting clears pending clips.")
                                .foregroundStyle(Color.ash)
                        }
                    }
                    if !model.visualStatus.isEmpty { Text(model.visualStatus) }
                    Text("Up to 150 corrected words and context hashes stay on this Mac. No video is saved.").foregroundStyle(Color.ash)
                    if model.memory.saveFailed { Text("Could not update saved corrections.").foregroundStyle(.orange) }
                    if model.memory.count > 0 || model.visualCount > 0 {
                        Button("Clear corrections and pending clips",role:.destructive) { model.forgetCorrections() }.disabled(model.visualTraining)
                    }
                }.padding(.top,9)
            }
            Divider()
            DisclosureGroup("Calibration") {
                VStack(alignment:.leading,spacing:10) {
                    if model.history.rounds > 0 {
                        Text("Last test · \(model.history.result)")
                        Text("\(model.history.rounds) rounds · \(model.history.saved) improvements saved").foregroundStyle(Color.ash)
                    }
                    Button("Practice words") { close(); model.beginCalibration() }
                    Button("Check position only") { close(); model.checkPosition() }
                    if model.reference != nil {
                        Button("Reset position") { Baseline.saved = nil; model.reference = nil }
                    }
                    if model.personal || model.history.rounds > 0 || !model.visualStatus.isEmpty {
                        Button("Delete learning data",role:.destructive) { confirmDelete = true }
                            .confirmationDialog("Delete the personal reader and score history?",isPresented:$confirmDelete) {
                                Button("Delete",role:.destructive) { close(); model.tune(reset:true) }
                            }
                    }
                }.disabled(!model.loaded || model.visualTraining).padding(.top,9)
            }
            if Location.bundledModels {
            Divider()
            Menu("Try a muted example") {
                ForEach(Sample.allCases,id:\.self) { sample in
                    Button(sample.title) { close(); model.start(demo:true,sample:sample) }
                }
            }.disabled(!model.loaded)
            }
        }.padding(20).frame(width:348).fixedSize(horizontal:false,vertical:true)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in model.hasAccess = AXIsProcessTrusted() }
    }
}
