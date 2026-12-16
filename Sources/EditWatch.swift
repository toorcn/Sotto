import AppKit

/// Short-lived observer for exactly one confirmed insertion. No keyboard or clipboard monitoring.
final class EditWatch {
    private let target: Destination
    private let baseCount: Int
    private let start: Int
    private let original: String
    var onEnd: (() -> Void)?
    private let wholeField: Bool
    private var timer: Timer?
    private let began = ProcessInfo.processInfo.systemUptime
    private var confirmed = false
    private var last = ""
    private var changed = 0.0
    private var learn: ((String) -> Void)?

    init?(target: Destination, text: String) {
        guard !text.isEmpty, text.utf16.count <= 2048 else { return nil }
        self.target = target
        original = text
        var r = CFRange()
        if let size = target.context[kAXNumberOfCharactersAttribute] as? NSNumber,
           let range = target.context[kAXSelectedTextRangeAttribute],
           CFGetTypeID(range) == AXValueGetTypeID(),
           AXValueGetValue(range as! AXValue,.cfRange,&r),
           r.location >= 0, r.length >= 0, r.location + r.length <= size.intValue {
            start = r.location
            baseCount = size.intValue - r.length
            wholeField = false
        } else {
            // Value-only composers are eligible only when empty before insertion.
            guard let field = target.matchingField(),
                  Destination.attribute(field,kAXValueAttribute) as? String == "" else { return nil }
            start = 0
            baseCount = 0
            wholeField = true
        }
    }

    func containsPayload() -> Bool {
        guard wholeField, let field = target.matchingField() else { return false }
        return Destination.attribute(field,kAXValueAttribute) as? String == original
    }

    func begin(_ callback: @escaping (String) -> Void) {
        learn = callback
        timer = Timer.scheduledTimer(withTimeInterval:0.25,repeats:true) { [weak self] _ in self?.check() }
        check()
    }

    func stop(keepingStable: Bool = true) {
        timer?.invalidate()
        timer = nil
        defer { onEnd?(); onEnd = nil }
        let callback = learn
        learn = nil
        if keepingStable && confirmed && !last.isEmpty && last != original &&
            ProcessInfo.processInfo.systemUptime - changed >= 0.45 {
            callback?(last)
        }
    }

    deinit { timer?.invalidate() }

    private func check() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - began < 30, let field = target.matchingField() else { stop(); return }
        if wholeField {
            guard let current = Destination.attribute(field,kAXValueAttribute) as? String,
                  current.utf16.count <= original.utf16.count+64 else { stop(); return }
            observe(current, at:now)
            return
        }
        guard
              let n = Destination.attribute(field,kAXNumberOfCharactersAttribute) as? NSNumber else {
            stop(); return
        }
        let count = n.intValue-baseCount
        if baseCount > 0 {
            var cursor = CFRange()
            guard let range = Destination.attribute(field,kAXSelectedTextRangeAttribute),
                  CFGetTypeID(range) == AXValueGetTypeID(),
                  AXValueGetValue(range as! AXValue,.cfRange,&cursor),
                  cursor.location >= start, cursor.location + cursor.length <= start + count else {
                stop(keepingStable:false); return
            }
        }
        guard count > 0, count <= original.utf16.count + 64, count <= 2048 else { stop(); return }
        var range = CFRange(location:start,length:count)
        guard let parameter = AXValueCreate(.cfRange,&range) else { stop(); return }
        var result: CFTypeRef?
        var value: String?
        if AXUIElementCopyParameterizedAttributeValue(field,kAXStringForRangeParameterizedAttribute as CFString,
                                                       parameter,&result) == .success {
            value = result as? String
        } else if start == 0 && baseCount == 0 {
            // Some chat editors expose only a value. Only use it if we own the whole draft.
            value = Destination.attribute(field,kAXValueAttribute) as? String
        }
        guard let current = value, current.utf16.count == count, !current.isEmpty else { stop(); return }
        observe(current, at:now)
    }

    private func observe(_ current: String, at now: Double) {
        if !confirmed {
            guard current == original else {
                if now-began > 0.8 { stop(keepingStable:false) }
                return
            }
            confirmed = true
        }
        guard !current.isEmpty else { stop(); return }
        if current != last {
            last = current
            changed = now
        } else if last != original && now-changed >= 1.6 {
            stop()
        }
    }
}
