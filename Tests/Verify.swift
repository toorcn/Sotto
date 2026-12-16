import SwiftUI
import AppKit
import Carbon
import AVFoundation

/// Compiled into a separate QA bundle only. It never requests camera or Accessibility.
private func snapshot(_ window: NSWindow, _ name: String) {
    guard let host = window.contentView else { return }
    host.layoutSubtreeIfNeeded()
    let rect = host.bounds
    guard let rep = host.bitmapImageRepForCachingDisplay(in: rect) else { return }
    host.cacheDisplay(in: rect, to: rep)
    let url = Location.root.appendingPathComponent(".build/\(name).png")
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
    print("Rendered \(name) \(rect.width) x \(rect.height)")
}

func verifyLaunch(_ model: Session, _ window: NSWindow, _ panel: NSPanel) {
    let original = model.keys[.dictate]
    let event = NSEvent.keyEvent(with: .keyDown, location:.zero, modifierFlags:[.control,.shift,.option],
        timestamp:0, windowNumber:window.windowNumber, context:nil, characters:"S",
        charactersIgnoringModifiers:"S", isARepeat:false, keyCode:UInt16(kVK_ANSI_S))!
    model.recordingKey = .dictate
    model.record(event)
    precondition(model.keys[.dictate].code == UInt32(kVK_ANSI_S) && model.recordingKey == nil)
    precondition(Bindings()[.dictate] == model.keys[.dictate])
    print("Rebound global shortcut",model.keys[.dictate].label)
    if model.register(.dictate,original) { try! model.assign(.dictate, key: original) }
    else { model.keys = Bindings(store:UserDefaults(suiteName:"local.sotto.film")!); model.shortcutActive = true }
    for action in [KeyAction.handsFree,.review,.show] {
        let alternate = BindingKey(code:UInt32(kVK_ANSI_J),mods:UInt32(controlKey|optionKey|shiftKey),name:"J")
        try! model.assign(action,key:alternate)
        precondition(model.keys[action] == alternate)
        try! model.assign(action,key:action.initial)
    }
    print("Extra global actions registered and reset")
    let prefs = NSWindow(contentRect:NSRect(x:0,y:0,width:368,height:600),styleMask:[.borderless],backing:.buffered,defer:false)
    let view = NSHostingView(rootView:Preferences(model:model,close:{}).preferredColorScheme(.dark))
    prefs.contentView = view
    prefs.backgroundColor = NSColor(Color.surface)
    prefs.setContentSize(view.fittingSize)
    snapshot(prefs,"Settings")
    var sent = false, imaged = false, completed = false
    let began = Date()
    print("Hotkey registered: \(model.shortcutActive), Camera authorization status \(AVCaptureDevice.authorizationStatus(for:.video).rawValue)")
    Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { timer in
        if !model.fault.isEmpty || !model.notice.isEmpty || -began.timeIntervalSinceNow > 95 {
            print("QA failure \(model.notice) \(model.fault)")
            exit(2)
        }
        if model.loaded && !sent {
            sent = true
            snapshot(window, "Desk")
            // Simulate a user position with scalar diagnostics, without opening a device.
            model.phase = .recording
            if CommandLine.arguments.contains("--studio") {
                let frames: [Sight] = [
                    Sight(hint:.dim,alignment:1,distance:1,light:0.24,elapsed:0,brightness:43),
                    Sight(hint:.left,alignment:0.47,distance:1,light:0.98,elapsed:1,brightness:112),
                    Sight(hint:.optimal,alignment:1,distance:1,light:1,elapsed:2,brightness:123,progress:0.62),
                    Sight(hint:.optimal,alignment:1,distance:1,light:1,elapsed:3,brightness:122)
                ]
                func shot(_ i:Int) {
                    if i == frames.count { model.toggleHUD?(false,false); model.dismiss(); model.start(demo:true); return }
                    model.checking = i < 3
                    model.sight = frames[i]
                    if i == 3 { model.toggleHUD?(true,false) }
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.44) {
                        snapshot(window,["Dim","Align","Steady","Green"][i])
                        if i == 3 { snapshot(panel,"ActiveHUD") }
                        shot(i+1)
                    }
                }
                shot(0)
                return
            }
            model.sight = Sight(hint:.left,alignment:0.47,distance:1,light:0.95,elapsed:82)
            model.toggleHUD?(true,false)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.36) {
                snapshot(window,"Move")
                snapshot(panel,"Panel")
                model.toggleHUD?(false,false)
                model.dismiss()
                model.start(demo: true, sample: CommandLine.arguments.contains("--test-pauses") ? .example : .short)
            }
        }
        if !imaged && model.example && model.sight.elapsed >= 0.72 && model.sight.visible {
            snapshot(window, "Tracking")
            imaged = true
        }
        if !completed && model.phase == .review {
            completed = true
            if CommandLine.arguments.contains("--test-pauses") {
                precondition(model.parts.count == 6)
                let last = model.parts.last!.choices
                model.choose(model.parts[0].choices.last!, in:0)
                precondition(model.parts.last!.choices == last && model.parts[0].selected > 0)
                print("Six sections survived pauses and a selective correction")
            }
            print("Example returned \(model.text) / \(model.alternatives) in \(model.millis ?? -1) ms")
            guard !model.text.isEmpty, imaged, !model.alternatives.isEmpty else { exit(3) }
            timer.invalidate()
            DispatchQueue.main.asyncAfter(deadline: .now()+0.4) {
                snapshot(window, "Result")
                model.toggleHUD?(true,true)
                DispatchQueue.main.asyncAfter(deadline: .now()+0.45) {
                    snapshot(panel, "Review")
                    model.toggleHUD?(false,false)
                    let next = model.alternatives.last!
                    let previous = model.parts.dropLast().map { $0.choices[$0.selected] }
                    model.choose(next)
                    guard model.text == (previous+[next]).joined(separator: " ") else { exit(4) }
                    model.clear()
                    model.start(demo:true, sample:.walk)
                    model.dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now()+0.7) {
                        guard model.phase == .idle, model.text.isEmpty else { exit(5) }
                        model.beginTuning()
                        DispatchQueue.main.asyncAfter(deadline: .now()+0.25) {
                            snapshot(window, "Practice")
                            let expected = model.prompt
                            model.start(demo:true,sample:.short)
                            var tries = 0
                            Timer.scheduledTimer(withTimeInterval:0.15,repeats:true) { check in
                                tries += 1
                                if tries > 130 { print("Score failed", model.notice); exit(7) }
                                guard let score = model.score else { return }
                                check.invalidate()
                                precondition(!score.heard.isEmpty && score.percent < 100 && model.prompt == expected)
                                print("Independent prediction",score.heard, "expected",expected, "score",score.percent)
                                snapshot(window,"BlindScore")
                                model.acceptSample()
                                precondition(model.samples.count == 1 && model.prompt != expected)
                                model.score = WordScore(model.prompt,"I will see them tomorrow")
                                DispatchQueue.main.asyncAfter(deadline:.now()+0.35) {
                                    snapshot(window,"WordScore")
                                    model.cancelTuning()
                                    precondition(model.samples.isEmpty && !model.calibrating && model.score == nil)
                                    print("Verified blind scoring, confirmation and cancellation.")
                                    NSApp.terminate(nil)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
