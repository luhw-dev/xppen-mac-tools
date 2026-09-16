import AppKit
import CoreGraphics

/// Prevent the vendor's pointer emulation from reaching CSP while touch shortcuts
/// are enabled. Never filter by timing alone: the exact originating app must match.
final class TouchMouseFilter {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var blockedButtons = Set<Int>()
    private var passedButtons = Set<Int>()
    var shouldBlock: () -> Bool = { false }
    var didBlock: () -> Void = {}
    var didFail: () -> Void = {}

    static let driverPath = "/Library/Application Support/PenDriver/XTouchDriver.app/Contents/MacOS/XTouchDriver"
    static let types: [CGEventType] = [.mouseMoved, .leftMouseDown, .leftMouseUp,
        .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
        .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]

    func start() -> Bool {
        if let tap, CFMachPortIsValid(tap) { return true }
        let mask = Self.types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let filter = Unmanaged<TouchMouseFilter>.fromOpaque(context).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    filter.didFail()
                    if let tap = filter.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                    return Unmanaged.passUnretained(event)
                }
                return filter.drop(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        let runSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        source = runSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    private func drop(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let pid = pid_t(event.getIntegerValueField(.eventSourceUnixProcessID))
        guard pid > 0,
              NSRunningApplication(processIdentifier: pid)?.executableURL?.path == Self.driverPath
        else { return false }
        let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        let block = filterDecision(type, button: button, active: shouldBlock())
        if block { didBlock() }
        return block
    }

    // Pure pairing policy, exercised without installing a tap or posting events.
    func filterDecision(_ type: CGEventType, button: Int, active: Bool) -> Bool {
        let down = [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type)
        let up = [.leftMouseUp, .rightMouseUp, .otherMouseUp].contains(type)
        let drag = [.leftMouseDragged, .rightMouseDragged, .otherMouseDragged].contains(type)
        let block: Bool
        if down {
            block = active
            if block { blockedButtons.insert(button) } else { passedButtons.insert(button) }
        } else if up {
            // Preserve each down/up pair even when focus or the toggle changes.
            block = blockedButtons.remove(button) != nil
            passedButtons.remove(button)
        } else if drag {
            block = blockedButtons.contains(button) || (!passedButtons.contains(button) && active)
        } else {
            block = active
        }
        return block
    }

    deinit {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
    }
}
