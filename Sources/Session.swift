import AppKit
import AVFoundation
import SwiftUI

final class Session: ObservableObject {
    enum Phase { case idle, opening, recording, processing, review }
    @Published var phase: Phase = .idle
    @Published var sight = Sight()
    @Published var device = ""
    @Published var fault = ""
    @Published var notice = ""
    @Published var text = ""
    @Published var live = ""
    @Published var alternatives: [String] = []
    @Published var millis: Int?
    @Published var example = false
    @Published var shortcutActive = false
    @Published var keys = Bindings()
    @Published var recordingKey: KeyAction?
    @Published var shortcutError = ""
    var register: (KeyAction, BindingKey) -> Bool = { _,_ in false }
    @Published var unavailable = Set<KeyAction>()

    func record(_ event: NSEvent) {
        guard let action = recordingKey else { return }
        if event.keyCode == 53 && BindingKey.flags(event) == 0 {
            recordingKey = nil
            shortcutError = ""
            return
        }
        do { try assign(action, key: BindingKey.capture(event, for: action)) }
        catch { shortcutError = error.localizedDescription }
    }

    func assign(_ action: KeyAction, key: BindingKey) throws {
        let callback = register
        try keys.change(action, to: key) { callback(action, $0) }
        unavailable.remove(action)
        if action == .dictate { shortcutActive = true }
        shortcutError = ""
        recordingKey = nil
    }

    @Published var memory = CorrectionMemory()
    @Published var learnEdits = UserDefaults.standard.object(forKey:"learnEdits") as? Bool ?? false {
        didSet {
            UserDefaults.standard.set(learnEdits,forKey:"learnEdits")
            if !learnEdits { stopLearning() }
        }
    }
    @Published var visualLearning = UserDefaults.standard.object(forKey:"visualLearning") as? Bool ?? false {
        didSet {
            UserDefaults.standard.set(visualLearning,forKey:"visualLearning")
            if !visualLearning { discardVisualData() }
        }
    }
    @Published private(set) var visualTraining = false
    @Published private(set) var visualCount = 0
    @Published private(set) var visualStatus = UserDefaults.standard.string(forKey:"visualOutcome") ?? ""
    private var visualTake: VisualTake?
    private var visualBatch = VisualBatch()
    private var visualTimer: Timer?
    private var lastEdit = 0.0

    private func discardVisualData() {
        visualTake = nil
        visualBatch = VisualBatch()
        visualCount = 0
        visualTimer?.invalidate()
        visualTimer = nil
    }

    private func collect(raw: String, shown: String, edited: String) {
        guard visualLearning, learnEdits, let take = visualTake else { return }
        let sample = take.label(raw:raw,shown:shown,edited:edited)
        lastEdit = Date.timeIntervalSinceReferenceDate
        visualBatch.update(take.id,sample,at:lastEdit)
        visualCount = visualBatch.items.count
        if visualCount > 0 && visualTimer == nil {
            visualTimer = Timer.scheduledTimer(withTimeInterval:4,repeats:true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                self.checkBatch()
            }
        }
    }

    private func checkBatch() {
        let now = Date.timeIntervalSinceReferenceDate
        visualBatch.expire(at:now)
        visualCount = visualBatch.items.count
        if visualCount == 0 {
            visualTimer?.invalidate()
            visualTimer = nil
            return
        }
        guard learnEdits, visualLearning, loaded, !busy, !fitting, !calibrating,
              !visualTraining, watcher == nil, now-lastEdit >= 8,
              let clips = visualBatch.take(at:now) else { return }
        visualCount = visualBatch.items.count
        visualTraining = true
        reader.personalize(clips,corrections:true) { [weak self] result in
            guard let self else { return }
            self.visualTraining = false
            switch result {
            case .failure(let error):
                self.fault = error.localizedDescription
                self.visualStatus = "Update interrupted. Restart the reader."
            case .success(let answer):
                if let report = answer.report {
                    self.personal = answer.personal == true
                    let verdict = report.kept ? "Updated" : "Kept previous model"
                    self.visualStatus = "\(verdict) · Test errors \(report.before) → \(report.after) on \(report.words) words"
                    UserDefaults.standard.set(self.visualStatus,forKey:"visualOutcome")
                } else { self.visualStatus = "Update failed. Previous model retained." }
            }
        }
    }

    private func expireTake() {
        guard let id = visualTake?.id else { return }
        DispatchQueue.main.asyncAfter(deadline:.now()+120) { [weak self] in
            if self?.visualTake?.id == id { self?.visualTake = nil }
        }
    }

    private var watcher: EditWatch?
    private var origin: DraftOrigin?
    private var savedOrigin: DraftOrigin?
    private var reviewOnly = false
    private var shortcutMode: KeyAction = .dictate

    func stopLearning() {
        discardVisualData()
        watcher?.stop(keepingStable:false)
        watcher = nil
        origin = nil
        savedOrigin = nil
    }

    func forgetCorrections() {
        stopLearning()
        memory.clear()
    }

    func acceptEdits() {
        guard learnEdits, let origin, !example, !calibrating else { return }
        guard text != origin.prefix + origin.shown else { return }
        if text.hasPrefix(origin.prefix) {
            collect(raw:origin.raw,shown:origin.shown,edited:String(text.dropFirst(origin.prefix.count)))
        }
        origin.correction(text, memory:&memory)
        self.origin = nil
    }

    @Published var copied = false
    @Published var target: Destination?
    @Published var hasAccess = AXIsProcessTrusted()
    @Published var personal = false
    @Published var calibrating = false
    @Published var checking = false
    @Published var reference = Baseline.saved
    @Published var fitting = false
    @Published var samples: [Phrase] = []
    @Published var pendingSample: Data?
    @Published var summary = ""
    @Published var score: WordScore?
    @Published var history = PracticeLog.load()
    @Published var hasReport = false
    @Published var introducing = false
    private var practiceAfterCheck = false
    private var round: [String] = Session.prompts
    static let morePrompts = [
        "Call me after work", "We can meet on Friday", "The train is almost here",
        "I need a little help", "When will you be ready", "Please bring me some water",
        "The meeting went well", "I can see the park", "Wait for me outside",
        "How was your morning", "Please close the door", "Can we finish this today",
        "I have a new idea", "What time does it start"
    ]
    static let prompts = [
        "Can you hear me now", "I will see you tomorrow", "What would you like for lunch",
        "Please open the window", "Let me know when you arrive", "We should go back home",
        "My phone is on the table", "I think we have enough time", "Would you like some coffee",
        "Send me a message later"
    ]
    var prompt: String { round[min(samples.count, round.count - 1)] }
    func beginCalibration() {
        beginTuning()
        if calibrating { introducing = true }
    }
    func startCalibration() {
        introducing = false
        if reference == nil {
            calibrating = false
            practiceAfterCheck = true
            checkPosition()
        } else { start() }
    }
    func redoSample() {
        guard !busy && calibrating && !fitting else { return }
        pendingSample = nil
        score = nil
        start()
    }
    @Published var autoInsert = UserDefaults.standard.object(forKey: "immediate") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoInsert, forKey: "immediate") }
    }

    var toggleHUD: ((Bool, Bool) -> Void)?
    var reveal: (() -> Void)?
    private let reader = Reader()
    private var capture: Capture?
    private var takeID = UUID()
    private var keyDown: Date?
    private var prefix = ""
    private var useHUD = false
    @Published var toggleOnly = UserDefaults.standard.bool(forKey: "toggleOnly") {
        didSet { UserDefaults.standard.set(toggleOnly, forKey: "toggleOnly") }
    }
    @Published private(set) var parts: [DraftPart] = []
    private var sectionNumber = 0
    private var missed = false
    private var intermediate = ""
    var hasReadings: Bool {
        !parts.isEmpty && parts.contains { $0.choices.count > 1 } && text == prefix + DraftPart.join(parts)
    }
    private var savedDraft: String?

    var busy: Bool { phase == .recording || phase == .processing || phase == .opening }
    var loaded: Bool { !device.isEmpty && fault.isEmpty }
    var isRecording: Bool { phase == .recording || phase == .opening }
    var recordingLabel: String {
        if phase == .processing { return "Finishing draft…" }
        if phase == .opening { return example ? "Opening example…" : "Starting camera…" }
        if !isRecording { return "Camera off" }
        if example { return "Silent example" }
        return sight.hint.title
    }

    @Published var needsDownload = false
    @Published var setupStatus = ""
    @Published var setupError = ""

    func boot(download: Bool = false) {
        guard !Location.bundledModels else { launchReader(); return }
        needsDownload = false
        setupError = ""
        setupStatus = "Checking model files…"
        Task { @MainActor in
            do {
                let ready = try await ModelStore.prepare(at: ModelStore.directory, download: download) { status in
                    self.setupStatus = status
                }
                setupStatus = ""
                if ready { launchReader() } else { needsDownload = true }
            } catch {
                setupStatus = ""
                setupError = error.localizedDescription
                needsDownload = true
            }
        }
    }

    private func launchReader() {
        fault = ""
        device = ""
        reader.start { [weak self] result in
            switch result {
            case .success(let info):
                self?.device = info.device == "mps" ? "Apple GPU" : "CPU"
                self?.personal = info.personal ?? false
            case .failure(let e): self?.fault = e.localizedDescription
            }
        }
    }

    func checkPosition() {
        guard !busy, !fitting, !calibrating else { return }
        let followedByPractice = practiceAfterCheck
        practiceAfterCheck = false
        dismiss()
        let id = takeID
        checking = true
        example = false
        phase = .opening
        let device = Capture(checking:true)
        capture = device
        device.update = { [weak self] value in
            DispatchQueue.main.async {
                guard let self, self.takeID == id else { return }
                self.sight = value
                self.phase = .recording
            }
        }
        device.measured = { [weak self] baseline in
            DispatchQueue.main.async {
                guard let self, self.takeID == id else { return }
                self.dismiss()
                Baseline.saved = baseline
                self.reference = baseline
                if followedByPractice { self.beginTuning() }
                else { self.notice = "Position saved on this Mac." }
            }
        }
        device.done = { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.takeID == id else { return }
                self.dismiss()
                if case .failure(let error) = result { self.notice = error.localizedDescription }
            }
        }
        device.open()
    }

    func shortcut(_ pressed: Bool, action hotkey: KeyAction = .dictate) {
        if hotkey == .show && recordingKey == nil {
            if pressed && !busy && !useHUD { reveal?() }
            return
        }
        if !pressed && hotkey != shortcutMode { return }
        if pressed && keyDown == nil { shortcutMode = hotkey }
        if checking { if pressed { dismiss() }; keyDown = nil; return }
        if let action = recordingKey {
            if pressed {
                if action == hotkey { recordingKey = nil; shortcutError = "" }
                else { shortcutError = "That shortcut is already assigned." }
            }
            keyDown = nil
            return
        }
        if introducing { if pressed { startCalibration() }; return }
        if calibrating && score != nil && !busy {
            if pressed { nextPhrase() }
            return
        }
        if fitting || (calibrating && (pendingSample != nil || !summary.isEmpty)) { keyDown = nil; return }
        if pressed {
            guard keyDown == nil else { return }
            keyDown = Date()
            guard !example || !busy else { return }
            if isRecording { stop(); return }
            guard !busy else { return }
            if calibrating || !loaded || AVCaptureDevice.authorizationStatus(for: .video) != .authorized {
                reveal?()
                if loaded { start() }
                return
            }
            if useHUD && phase == .review { dismiss() }
            start(destination: Destination.current(), review: hotkey == .review)
        } else {
            defer { keyDown = nil }
            guard let when = keyDown, isRecording, !example else { return }
            if hotkey != .handsFree && !toggleOnly && -when.timeIntervalSinceNow >= 0.34 { stop() }
        }
    }

    func start(demo: Bool = false, sample: Sample = .short, destination: Destination? = nil, review: Bool = false) {
        guard loaded, !busy, !fitting else { return }
        if calibrating { score = nil; pendingSample = nil }
        if useHUD && !busy { dismiss() }
        watcher?.stop()
        watcher = nil
        reviewOnly = review
        if destination != nil || demo {
            if savedDraft == nil { savedOrigin = origin }
        } else if !calibrating { acceptEdits() }
        origin = nil
        visualTake = !demo && !calibrating && learnEdits && visualLearning ? VisualTake() : nil
        if destination != nil || demo {
            if savedDraft == nil { savedDraft = text }
        } else if let savedDraft {
            text = savedDraft
            self.savedDraft = nil
            exampleResult = false
        }
        let token = UUID()
        takeID = token
        example = demo
        target = destination
        useHUD = destination != nil
        notice = ""
        copied = false
        millis = nil
        live = ""
        alternatives = []
        prefix = demo || useHUD || exampleResult ? "" : text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prefix.isEmpty { prefix += " " }
        sight = Sight()
        phase = .opening
        intermediate = ""
        parts = []
        missed = false
        sectionNumber = 0
        if useHUD { toggleHUD?(true, false) }
        let camera = Capture(calibration: calibrating, baseline: demo ? nil : reference)
        capture = camera
        camera.update = { [weak self] value in
            DispatchQueue.main.async {
                guard let self, token == self.takeID, self.isRecording else { return }
                self.phase = .recording
                self.sight = value
            }
        }
        camera.previewText = { [weak self] pixels in
            DispatchQueue.main.async {
                guard let self, token == self.takeID, self.isRecording, !self.calibrating else { return }
                let index = self.sectionNumber
                self.reader.decode(pixels, final: false) { [weak self] result in
                    guard let self, token == self.takeID, self.isRecording, index == self.sectionNumber else { return }
                    if case .success(let reading) = result {
                        self.intermediate = reading.choices?.first ?? ""
                        self.updateLive()
                    }
                }
            }
        }
        camera.segment = { [weak self] segment in
            DispatchQueue.main.async {
                guard let self, token == self.takeID else { return }
                self.sectionNumber += 1
                let index = self.sectionNumber
                if self.calibrating {
                    if index == 1 { self.pendingSample = segment.pixels }
                    return
                }
                self.reader.decode(segment.pixels, final: true) { [weak self] result in
                    guard let self, token == self.takeID else { return }
                    if index == self.sectionNumber { self.intermediate = "" }
                    switch result {
                    case .failure(let error):
                        self.fault = error.localizedDescription
                        self.missed = true
                        if self.isRecording { self.stop() }
                    case .success(let reading):
                        self.millis = (self.millis ?? 0) + reading.ms
                        if let choices = reading.choices, !choices.isEmpty {
                            self.visualTake?.append(segment,prediction:choices[0])
                            self.parts.append(DraftPart(choices: choices, overlap: segment.overlap))
                        } else { self.missed = true }
                    }
                    self.updateLive()
                }
            }
        }
        camera.done = { [weak self] result in
            DispatchQueue.main.async {
                guard let self, token == self.takeID else { return }
                self.phase = .processing
                self.capture = nil
                self.sight = Sight()
                if self.calibrating {
                    guard case .success(false) = result, self.sectionNumber == 1,
                          let clip = self.pendingSample, clip.count <= 175 * Timeline.bytes else {
                        self.pendingSample = nil
                        if case .failure(let error) = result { self.fail(error.localizedDescription) }
                        else { self.fail("Try the full prompt again in one clear take.") }
                        return
                    }
                    // Decode exactly as for ordinary dictation. The prompt is never an input.
                    self.reader.decode(clip, final: true) { [weak self] response in
                        guard let self, self.takeID == token, self.calibrating else { return }
                        switch response {
                        case .success(let reading):
                            self.score = WordScore(self.prompt, reading.choices?.first ?? "")
                            self.phase = .idle
                        case .failure(let error):
                            self.cancelTuning()
                            self.fault = error.localizedDescription
                        }
                    }
                    return
                }
                // Final chunks and this barrier enter the same serial queue in capture order.
                self.reader.afterDecoding { [weak self] in
                    guard let self, token == self.takeID else { return }
                    switch result {
                    case .failure(let error):
                        if self.parts.isEmpty { self.fail(error.localizedDescription); return }
                        self.missed = true
                    case .success(let skipped): self.missed = self.missed || skipped
                    }
                    self.completeDraft()
                }
            }
        }
        if demo { camera.example(sample) } else { camera.open() }
    }

    private var exampleResult = false
    var showingExample: Bool { exampleResult }

    private func updateLive() {
        live = [DraftPart.join(parts), intermediate].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func completeDraft() {
        guard !parts.isEmpty else {
            fail(fault.isEmpty ? "No clear words detected. Try again in good light." : "Restart the reader in Sotto.")
            return
        }
        live = ""
        if missed { visualTake = nil }
        expireTake()
        let raw = DraftPart.join(parts)
        if learnEdits && !example && !missed {
            let corrected = memory.apply(raw)
            if corrected != raw {
                parts = [DraftPart(choices:[corrected,raw],overlap:false)]
            }
            origin = DraftOrigin(raw:raw,shown:corrected,prefix:prefix)
        }
        alternatives = parts.last?.choices ?? []
        exampleResult = example
        text = prefix + DraftPart.join(parts)
        phase = .review
        if missed { notice = "Check the draft for gaps in tracking or poor light." }
        guard useHUD, let target else { return }
        hasAccess = AXIsProcessTrusted()
        if !reviewOnly && autoInsert && !missed && target.canInsert {
            deliver(text, to:target)
            return
        }
        if !hasAccess { notice = "Allow Accessibility for automatic paste, then try the shortcut again." }
        else if !target.canInsert && !missed { notice = "Click the message field before starting dictation." }
        toggleHUD?(true, true)
    }

    private func deliver(_ payload: String, to target: Destination) {
        let id = takeID
        phase = .processing
        let watch = learnEdits && origin != nil ? EditWatch(target: target, text: payload) : nil
        let source = origin
        target.insert(payload) { [weak self] success in
            guard let self, self.takeID == id else { return }
            if success || watch?.containsPayload() == true {
                self.acceptEdits()
                if self.learnEdits, let source, let watch {
                    self.watcher = watch
                    watch.onEnd = { [weak self] in
                        self?.watcher = nil
                        self?.visualTake = nil
                    }
                    watch.begin { [weak self] corrected in
                        guard let self, self.learnEdits else { return }
                        self.collect(raw:source.raw,shown:payload,edited:corrected)
                        self.memory.learn(original:source.raw, displayed:payload, edited:corrected)
                    }
                }
                self.dismiss()
                return
            }
            self.phase = .review
            self.notice = "Couldn’t confirm insertion. Check the chat before copying."
            self.toggleHUD?(true, true)
        }
    }

    private func fail(_ message: String) {
        visualTake = nil
        notice = message
        phase = .idle
        live = ""
        sight = Sight()
        if useHUD {
            toggleHUD?(true, false)
            let id = takeID
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
                if let self, self.takeID == id { self.dismiss() }
            }
        }
    }

    func stop() {
        if phase == .processing || phase == .opening || example { dismiss(); return }
        guard phase == .recording else { return }
        phase = .processing
        capture?.end()
    }

    func dismiss() {
        if watcher == nil { visualTake = nil }
        if calibrating && busy { pendingSample = nil; score = nil }
        checking = false
        takeID = UUID()
        parts = []
        intermediate = ""
        let cancelledExample = example && busy && !exampleResult
        capture?.cancel()
        capture = nil
        sight = Sight()
        phase = .idle
        live = ""
        notice = ""
        target = nil
        if cancelledExample { savedDraft = nil }
        if useHUD {
            toggleHUD?(false, false)
            origin = savedOrigin
            savedOrigin = nil
            if let savedDraft { text = savedDraft }
            savedDraft = nil
            prefix = ""
            alternatives = []
            exampleResult = false
            millis = nil
        }
        useHUD = false
    }

    func choose(_ value: String, in section: Int? = nil) {
        let index = section ?? (parts.count - 1)
        guard hasReadings, parts.indices.contains(index),
              let choice = parts[index].choices.firstIndex(of: value) else { return }
        parts[index].selected = choice
        text = prefix + DraftPart.join(parts)
        copied = false
    }

    func clear() {
        origin = savedOrigin
        savedOrigin = nil
        text = savedDraft ?? ""
        savedDraft = nil
        alternatives = []
        prefix = ""
        millis = nil
        copied = false
        exampleResult = false
        if !busy { dismiss() }
    }

    func copy() {
        guard !text.isEmpty else { return }
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(text, forType: .string) {
            acceptEdits()
            copied = true
            if useHUD { dismiss() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.copied = false }
        }
    }

    func commit() {
        guard let target, target.canInsert else { copy(); return }
        let payload = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = takeID
        guard !payload.isEmpty else { return }
        toggleHUD?(false, false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self, self.takeID == id, self.phase == .review, self.target?.pid == target.pid else { return }
            self.deliver(payload, to:target)
        }
    }

    func beginTuning() {
        guard loaded, !busy, !fitting, !visualTraining else { return }
        dismiss()
        if exampleResult { clear() }
        summary = ""
        score = nil
        introducing = false
        let pool = Array(Self.prompts.prefix(7)) + Self.morePrompts
        let offset = (history.rounds % 3) * 7
        round = Array(pool[offset..<(offset+7)]) + Array(Self.prompts.suffix(3))
        samples = []
        pendingSample = nil
        calibrating = true
    }

    func nextPhrase() {
        guard score != nil, !busy, pendingSample != nil, !fitting else { return }
        acceptSample()
        if !fitting { start() }
    }

    func acceptSample() {
        guard let pendingSample, score != nil, !busy, !fitting else { return }
        samples.append(Phrase(text: prompt, pixels: pendingSample))
        self.pendingSample = nil
        score = nil
        if samples.count == Self.prompts.count { tune(reset: false) }
    }

    func cancelTuning() {
        guard !fitting else { return }
        dismiss()
        samples = []
        pendingSample = nil
        calibrating = false
        introducing = false
        score = nil
        summary = ""
    }

    func tune(reset: Bool) {
        guard !fitting, !busy, !visualTraining, reset || samples.count == Self.prompts.count else { return }
        if reset {
            watcher?.stop(keepingStable:false)
            discardVisualData()
        }
        dismiss()
        hasReport = false
        fitting = true
        calibrating = true
        summary = ""
        reader.personalize(reset ? [] : samples) { [weak self] result in
            guard let self else { return }
            self.fitting = false
            self.samples = []
            switch result {
            case .failure(let e):
                self.calibrating = false
                self.fault = e.localizedDescription
            case .success(let answer):
                self.personal = answer.personal ?? false
                if let issue = answer.issue {
                    self.summary = "Couldn’t update the local profile (\(issue)). The previous reader is still in use."
                } else if let report = answer.report {
                    self.hasReport = true
                    self.history.record(before:report.before, after:report.after, words:report.words, kept:report.kept)
                    self.summary = report.kept ? "Improved reader saved" : "Current reader kept"
                } else {
                    UserDefaults.standard.removeObject(forKey: PracticeLog.storageKey)
                    self.visualStatus = ""
                    UserDefaults.standard.removeObject(forKey:"visualOutcome")
                    self.history = PracticeLog()
                    self.summary = "Personal profile deleted. The original reader is active."
                }
            }
        }
    }
}
