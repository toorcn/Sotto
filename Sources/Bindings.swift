import AppKit
import Carbon

enum KeyAction: String, CaseIterable {
    case dictate = "Dictate", handsFree = "Hands-free", review = "Review first", show = "Show Sotto", accept = "Insert or copy", cancel = "Cancel"
    static let empty = BindingKey(code:65535,mods:0,name:"Unassigned")
    var global: Bool { self != .accept && self != .cancel }
    var initial: BindingKey {
        switch self {
        case .dictate: return BindingKey(code: UInt32(kVK_Space), mods: UInt32(controlKey|optionKey), name: "Space")
        case .handsFree, .review, .show: return Self.empty
        case .accept: return BindingKey(code: UInt32(kVK_Return), mods: 0, name: "Return")
        case .cancel: return BindingKey(code: UInt32(kVK_Escape), mods: 0, name: "Esc")
        }
    }
}

struct BindingKey: Codable, Equatable {
    let code: UInt32
    let mods: UInt32
    let name: String
    var label: String {
        if self == KeyAction.empty { return "Set shortcut" }
        var labels: [String] = []
        if mods & UInt32(controlKey) != 0 { labels.append("⌃") }
        if mods & UInt32(optionKey) != 0 { labels.append("⌥") }
        if mods & UInt32(shiftKey) != 0 { labels.append("⇧") }
        if mods & UInt32(cmdKey) != 0 { labels.append("⌘") }
        return (labels + [name]).joined(separator: " ")
    }

    static func flags(_ event: NSEvent) -> UInt32 {
        var mods: UInt32 = 0
        if event.modifierFlags.contains(.control) { mods |= UInt32(controlKey) }
        if event.modifierFlags.contains(.option) { mods |= UInt32(optionKey) }
        if event.modifierFlags.contains(.shift) { mods |= UInt32(shiftKey) }
        if event.modifierFlags.contains(.command) { mods |= UInt32(cmdKey) }
        return mods
    }

    func matches(_ event: NSEvent) -> Bool {
        code == UInt32(event.keyCode) && Self.flags(event) == mods
    }
    func same(as other: BindingKey) -> Bool { code == other.code && mods == other.mods }

    static func capture(_ event: NSEvent, for action: KeyAction) throws -> Self {
        let functions = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12,kVK_F13,kVK_F14,kVK_F15,kVK_F16,kVK_F17,kVK_F18,kVK_F19,kVK_F20]
        let names = [kVK_Space:"Space", kVK_Return:"Return", kVK_Escape:"Esc", kVK_Tab:"Tab",
                     kVK_LeftArrow:"←", kVK_RightArrow:"→", kVK_UpArrow:"↑", kVK_DownArrow:"↓",
                     kVK_Delete:"Delete", kVK_ANSI_KeypadEnter:"Enter"]
        let code = Int(event.keyCode)
        let mods = flags(event)
        let function = functions.firstIndex(of: code)
        let normal = event.charactersIgnoringModifiers?.uppercased() ?? ""
        let title = names[code] ?? function.map { "F\($0+1)" } ?? normal
        if code == kVK_Escape && mods == 0 && action != .cancel {
            throw ReadIssue("Use Esc to stop recording.")
        }
        let plain = !action.global && (code == kVK_Return || code == kVK_Escape || code == kVK_ANSI_KeypadEnter)
        guard !title.isEmpty, !title.unicodeScalars.contains(where: { $0.properties.generalCategory == .privateUse }),
              function != nil || plain || mods & UInt32(controlKey|optionKey|cmdKey) != 0 else {
            throw ReadIssue("Include ⌃, ⌥ or ⌘, or choose a function key.")
        }
        if mods == UInt32(cmdKey) && [kVK_ANSI_Q,kVK_ANSI_W,kVK_ANSI_X,kVK_ANSI_C,kVK_ANSI_V,kVK_ANSI_A,kVK_ANSI_Z,kVK_Tab,kVK_ANSI_H].contains(code) {
            throw ReadIssue("Choose a combination that leaves standard Mac commands available.")
        }
        return Self(code: UInt32(code), mods: mods, name: title)
    }
}

struct Bindings {
    private var keys: [KeyAction: BindingKey] = [:]
    private let store: UserDefaults
    init(store: UserDefaults = .standard) {
        self.store = store
        for action in KeyAction.allCases {
            if let data = store.data(forKey: "key." + action.rawValue),
               let key = try? JSONDecoder().decode(BindingKey.self, from: data) { keys[action] = key }
        }
    }
    subscript(_ action: KeyAction) -> BindingKey { keys[action] ?? action.initial }
    mutating func change(_ action: KeyAction, to key: BindingKey, register: (BindingKey) -> Bool) throws {
        guard key == KeyAction.empty || !KeyAction.allCases.contains(where: { $0 != action && self[$0].same(as:key) }) else {
            throw ReadIssue("Another Sotto action already uses that shortcut.")
        }
        if action.global && !register(key) {
            throw ReadIssue("That shortcut is unavailable. Try another one.")
        }
        keys[action] = key
        store.set(try JSONEncoder().encode(key), forKey: "key." + action.rawValue)
    }
}
