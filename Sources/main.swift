import SwiftUI
import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Session()
    private var window: NSWindow!
    private var panel: OverlayPanel!
    private var shortcuts: [KeyAction:Shortcut] = [:]
    private var status: NSStatusItem!
    private var monitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        buildMenus()
        let host = NSHostingView(rootView: Desktop(model: model))
        let size = host.fittingSize
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Sotto"
        window.backgroundColor = NSColor(Color.surface)
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.contentView = host
        window.center()

        panel = OverlayPanel(contentRect: NSRect(x:0,y:0,width:500,height:225),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = true
        let hud = NSHostingView(rootView: Overlay(model: model))
        hud.sizingOptions = []
        panel.contentView = hud
        model.toggleHUD = { [weak self] up, review in self?.showPanel(up, review: review) }
        model.reveal = { [weak self] in self?.showMain() }
        for (index,action) in KeyAction.allCases.enumerated() where action.global {
            let item = Shortcut(binding:model.keys[action],identifier:UInt32(index+1)) { [weak self] pressed in
                self?.model.shortcut(pressed,action:action)
            }
            shortcuts[action] = item
            if !item.active && model.keys[action] != KeyAction.empty { model.unavailable.insert(action) }
        }
        model.shortcutActive = shortcuts[.dictate]?.active == true
        model.register = { [weak self] action,key in self?.shortcuts[action]?.register(key) == true }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if self.model.recordingKey != nil {
                if !event.isARepeat { self.model.record(event) }
                return nil
            }
            if self.model.keys[.cancel].matches(event) && (self.panel.isVisible || self.model.busy) {
                if self.model.calibrating { self.model.cancelTuning() } else { self.model.dismiss() }
                return nil
            }
            if self.panel.isKeyWindow && self.model.keys[.accept].matches(event) && self.model.phase == .review {
                self.model.commit()
                return nil
            }
            return event
        }
        showMain()
        model.boot()
        #if VERIFY
        verifyLaunch(self.model, self.window, self.panel)
        #endif
    }

    private func showPanel(_ up: Bool, review: Bool) {
        guard up else { panel.orderOut(nil); return }
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        guard let rect = screen?.visibleFrame else { return }
        let size = CGSize(width: review ? 490 : 440, height: review ? 277 : 158)
        panel.setFrame(NSRect(x: rect.midX - size.width / 2, y: rect.minY + 35, width: size.width,
                              height: size.height), display: true)
        panel.orderFrontRegardless()
        if review { panel.makeKey() }
    }

    @objc func showMain() {
        if panel?.isVisible == true { model.dismiss() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMain()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if model.calibrating && !model.fitting { model.cancelTuning() }
        else if model.busy && model.target == nil { model.dismiss() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.dismiss()
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    private func buildMenus() {
        let menu = NSMenu()
        let root = NSMenuItem()
        root.submenu = NSMenu(title: "Sotto")
        root.submenu?.addItem(withTitle: "Show Sotto", action: #selector(showMain), keyEquivalent: "0").target = self
        root.submenu?.addItem(withTitle: "Hide Sotto", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        root.submenu?.addItem(.separator())
        root.submenu?.addItem(withTitle: "Quit Sotto", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(root)
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),
                                      ("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        menu.addItem(withTitle: "Edit", action:nil,keyEquivalent:"").submenu = edit
        let windows = NSMenu(title: "Window")
        windows.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        windows.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        menu.addItem(withTitle:"Window",action:nil,keyEquivalent:"").submenu = windows
        NSApp.mainMenu = menu

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "captions.bubble",accessibilityDescription: "Sotto")
        status.button?.toolTip = "Sotto · Silent dictation"
        let tray = NSMenu()
        tray.addItem(withTitle:"Open Sotto", action:#selector(showMain),keyEquivalent:"").target = self
        tray.addItem(.separator())
        tray.addItem(withTitle:"Quit Sotto",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        status.menu = tray
    }
}

signal(SIGPIPE, SIG_IGN)
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
