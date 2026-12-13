import AppKit
import Carbon

/// Register only the actual shortcut. Sotto never installs a global keystroke monitor.
final class Shortcut {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onChange: (Bool) -> Void
    private(set) var active = false

    private var registered: BindingKey?

    init(binding: BindingKey, _ change: @escaping (Bool) -> Void) {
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
            guard status == noErr, keyID.signature == 0x534F5454, keyID.id == 1 else {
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
        if registered?.same(as: binding) == true { return true }
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x534F5454, id: 1)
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
    let selection: CFTypeRef?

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
        let field = focused(pid: app.processIdentifier)
        return Destination(pid: app.processIdentifier, name: app.localizedName ?? "Previous app",
                           field: field, selection: field.flatMap { attribute($0, kAXSelectedTextRangeAttribute) })
    }

    var canInsert: Bool {
        guard let field, AXIsProcessTrusted() else { return false }
        if (Self.attribute(field, kAXSubroleAttribute) as? String) == "AXSecureTextField" { return false }
        var writable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(field, kAXSelectedTextAttribute as CFString, &writable) == .success
            && writable.boolValue
    }

    // No Return, keyboard simulation, app activation or clipboard replacement.
    // Refuse to write if focus moved while the result was being prepared.
    func insert(_ text: String) -> Bool {
        guard !text.isEmpty, canInsert, let field,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let now = Self.focused(pid: pid), CFEqual(now, field) else { return false }
        if let selection {
            guard let location = Self.attribute(now, kAXSelectedTextRangeAttribute),
                  CFEqual(location, selection) else { return false }
        }
        return AXUIElementSetAttributeValue(now, kAXSelectedTextAttribute as CFString, text as CFString) == .success
    }

    static func requestAccess() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }
}
