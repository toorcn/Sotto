import AppKit
import Carbon

/// Register only the actual shortcut. Sotto never installs a global keystroke monitor.
final class Shortcut {
    private let identifier: UInt32
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onChange: (Bool) -> Void
    private(set) var active = false

    private var registered: BindingKey?

    init(binding: BindingKey, identifier: UInt32 = 1, _ change: @escaping (Bool) -> Void) {
        self.identifier = identifier
        onChange = change
        var kinds = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, event, source in
            guard let event, let source else { return OSStatus(eventNotHandledErr) }
            var keyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &keyID)
            guard status == noErr, keyID.signature == 0x534F5454, keyID.id == Unmanaged<Shortcut>.fromOpaque(source).takeUnretainedValue().identifier else {
                return OSStatus(eventNotHandledErr)
            }
            let obj = Unmanaged<Shortcut>.fromOpaque(source).takeUnretainedValue()
            obj.onChange(GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, 2, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status == noErr { _ = register(binding) }
    }

    func register(_ binding: BindingKey) -> Bool {
        guard handler != nil else { return false }
        if binding == KeyAction.empty {
            if let key { UnregisterEventHotKey(key) }
            key = nil
            registered = nil
            active = false
            return true
        }
        if registered?.same(as: binding) == true { return true }
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x534F5454, id: identifier)
        guard RegisterEventHotKey(binding.code, binding.mods, id, GetApplicationEventTarget(), 0, &next) == noErr else {
            return false
        }
        if let key { UnregisterEventHotKey(key) }
        key = next
        registered = binding
        active = true
        return true
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

struct Destination {
    let pid: pid_t
    let name: String
    let field: AXUIElement?
    let context: [String:CFTypeRef]
    let title: String?

    static func attribute(_ element: AXUIElement, _ attr: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &value) == .success else { return nil }
        return value
    }

    static func focused(pid: pid_t) -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.22)
        guard let value = attribute(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.22)
        return element
    }

    static func current() -> Destination? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let field = focused(pid: app.processIdentifier).flatMap { editable($0) ? $0 : nil }
        var fields: [String:CFTypeRef] = [:]
        if let field {
            for key in [kAXWindowAttribute,kAXSelectedTextRangeAttribute,kAXNumberOfCharactersAttribute,
                        kAXIdentifierAttribute,kAXDescriptionAttribute,kAXPlaceholderValueAttribute] {
                fields[key] = attribute(field,key)
            }
        }
        let title = field.flatMap(window).flatMap { attribute($0,kAXTitleAttribute) as? String }
        return Destination(pid:app.processIdentifier,name:app.localizedName ?? "Previous app",
                           field:field,context:fields,title:title)
    }

    private static func editable(_ element: AXUIElement) -> Bool {
        let role = attribute(element, kAXRoleAttribute) as? String ?? ""
        let subrole = attribute(element, kAXSubroleAttribute) as? String ?? ""
        guard subrole != "AXSecureTextField",
              (attribute(element, "AXProtectedContent") as? Bool) != true,
              (attribute(element, kAXEnabledAttribute) as? Bool) != false else { return false }
        return ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role)
            || (attribute(element, "AXEditable") as? Bool) == true
    }

    var canInsert: Bool { field != nil && AXIsProcessTrusted() }

    func matchingField() -> AXUIElement? {
        guard let field, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let now = Self.focused(pid:pid), CFEqual(field,now), Self.editable(now) else { return nil }
        for (name, value) in context where name != kAXSelectedTextRangeAttribute && name != kAXNumberOfCharactersAttribute && name != kAXPlaceholderValueAttribute {
            guard let current = Self.attribute(now,name), CFEqual(current,value) else { return nil }
        }
        if let title {
            guard let window = Self.window(now), Self.attribute(window,kAXTitleAttribute) as? String == title else { return nil }
        }
        return now
    }

    private func unchanged() -> AXUIElement? {
        guard let now = matchingField() else { return nil }
        for key in [kAXNumberOfCharactersAttribute,kAXSelectedTextRangeAttribute,kAXPlaceholderValueAttribute] {
            if let value = context[key] {
                guard let current = Self.attribute(now,key), CFEqual(current,value) else { return nil }
            }
        }
        return now
    }

    static func window(_ element: AXUIElement) -> AXUIElement? {
        guard let value = attribute(element, kAXWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    // Never send Return. Prefer atomic insertion at the original accessibility element.
    func insert(_ text: String, completion: @escaping (Bool) -> Void) {
        guard !text.isEmpty, let now = unchanged() else { completion(false); return }
        var writable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(now, kAXSelectedTextAttribute as CFString, &writable) == .success,
           writable.boolValue,
           AXUIElementSetAttributeValue(now,kAXSelectedTextAttribute as CFString,text as CFString) == .success {
            completion(true)
            return
        }
        paste(text, completion: completion)
    }

    func paste(_ text: String, completion: @escaping (Bool) -> Void) {
        guard !text.isEmpty, unchanged() != nil,
              let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:true),
              let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_V),keyDown:false)
        else { completion(false); return }
        let board = NSPasteboard.general
        let prior = board.changeCount
        var saved: [NSPasteboardItem] = []
        var bytes = 0
        for item in board.pasteboardItems ?? [] {
            let clone = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType:type) else { completion(false); return }
                bytes += data.count
                guard bytes <= 32*1024*1024, clone.setData(data,forType:type) else { completion(false); return }
            }
            saved.append(clone)
        }
        guard unchanged() != nil, board.changeCount == prior else { completion(false); return }
        let draft = NSPasteboardItem()
        draft.setString(text, forType:.string)
        draft.setData(Data(),forType:.init("org.nspasteboard.TransientType"))
        board.clearContents()
        guard board.writeObjects([draft]) else {
            if !saved.isEmpty { board.writeObjects(saved) }
            completion(false); return
        }
        let ownChange = board.changeCount
        func restore() {
            guard board.changeCount == ownChange else { return }
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
        guard unchanged() != nil, board.changeCount == ownChange else {
            restore(); completion(false); return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) {
            restore()
            guard let field, let now = Self.focused(pid:pid), CFEqual(now,field) else { completion(false); return }
            let changed = [kAXSelectedTextRangeAttribute,kAXNumberOfCharactersAttribute].contains { key in
                guard let old = context[key], let current = Self.attribute(now,key) else { return false }
                return !CFEqual(old,current)
            }
            completion(changed)
        }
    }

    static func requestAccess() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }
}
