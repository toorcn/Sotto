import AppKit

/// Only targets the throwaway text field owned by this test's child process.
@main
final class FieldTest {
    static func main() throws {
        if !CommandLine.arguments.contains("--own-field") {
            guard AXIsProcessTrusted() else {
                print("No Accessibility permission. Did not request it. Copy fallback only.")
                return
            }
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            process.arguments = ["--own-field"]
            try process.run()
            defer { if process.isRunning { process.terminate() } }
            for n in 0..<50 {
                RunLoop.current.run(until:Date().addingTimeInterval(0.1))
                let pid = process.processIdentifier
                if n == 12 || n == 36 {
                    print("Test field foreground:", NSWorkspace.shared.frontmostApplication?.processIdentifier == pid)
                    if let f = Destination.focused(pid:pid) {
                        print("Test element", Destination.attribute(f,kAXRoleAttribute) ?? "?" as CFString)
                        var writable: DarwinBoolean = false
                        let status = AXUIElementIsAttributeSettable(f, kAXSelectedTextAttribute as CFString, &writable)
                        print("Test field writable", status.rawValue, writable.boolValue)
                    } else { print("Field unavailable") }
                }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                      let dest = Destination.current(), dest.pid == pid, dest.canInsert else { continue }
                var outcome: Bool?
                let perform = CommandLine.arguments.contains("--paste") ? dest.paste : dest.insert
                perform("Private app check") { outcome = $0 }
                RunLoop.current.run(until: Date().addingTimeInterval(0.58))
                guard outcome == true else { print("Insertion failed"); exit(2) }
                dest.insert("Stale selection") { if $0 { exit(3) } }
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { exit(4) }
                print("Verified insertion in isolated field and stale selection refusal.")
                return
            }
            print("No supported test target found"); exit(6)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let menu = NSMenu()
        menu.addItem(withTitle:"Test",action:nil,keyEquivalent:"").submenu = NSMenu(title:"Test")
        let edit = NSMenu(title:"Edit")
        edit.addItem(withTitle:"Paste",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        menu.addItem(withTitle:"Edit",action:nil,keyEquivalent:"").submenu = edit
        app.mainMenu = menu
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:375,height:92),
                              styleMask:[.titled],backing:.buffered,defer:false)
        window.title = "Sotto · temporary insertion check"
        let text = NSTextView(frame:NSRect(x:10,y:12,width:353,height:66))
        text.isRichText = false
        window.contentView?.addSubview(text)
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
        window.makeFirstResponder(text)
        Timer.scheduledTimer(withTimeInterval:0.15,repeats:true) { timer in
            guard !text.string.isEmpty else { return }
            timer.invalidate()
            DispatchQueue.main.asyncAfter(deadline:.now()+1.0) { exit(text.string == "Private app check" ? 0 : 1) }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+7) { exit(5) }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35) {
            app.activate(ignoringOtherApps:true)
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(text)
        }
        app.run()
    }
}
