import AppKit

// The calibration logic lives in Calibration/calibration.py, which build.sh copies into
// the app. It runs every change to the driver as a transaction and keeps the
// measurements of this panel in ~/.config/xppen/calibration, next to the pen models.
enum CalibrationScript {
    static let data = URL(fileURLWithPath:
        ProcessInfo.processInfo.environment["XPPEN_CALIBRATION_DIR"]
        ?? NSString(string: "~/.config/xppen/calibration").expandingTildeInPath)
    static var session: URL { data.appendingPathComponent("session") }

    static var script: URL? {
        if let path = ProcessInfo.processInfo.environment["XPPEN_CALIBRATION_SCRIPT"] { return URL(fileURLWithPath: path) }
        return Bundle.main.url(forResource: "calibration", withExtension: "py")
    }

    @discardableResult
    static func run(_ args: String...) throws -> String {
        guard let script, FileManager.default.fileExists(atPath: script.path) else {
            throw NSError(domain: "Calibration", code: 2, userInfo: [NSLocalizedDescriptionKey:
                "O script de calibração não está no app. Compile de novo com Configurator/build.sh."])
        }
        let p = Process(); let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = [script.path] + args
        p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let text = (String(data: out, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if p.terminationStatus != 0 { throw NSError(domain: "Calibration", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
        return text
    }
}

// While measuring, the cursor sits wherever the pen reads — which is the very offset
// being measured — and it covers the cross. Only the physical tip should be looked at.
class MeasureView: NSView {
    private static let blank = NSCursor(image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)
    override var acceptsFirstResponder: Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: Self.blank) }

    /// Which end of the pen is near the panel; taps with the eraser are not measured.
    var eraserNear: Bool { CalibrationSession.shared.eraserNear }

    func drawText(_ s: String, in rect: NSRect, size: CGFloat, bold: Bool = false, color: NSColor = .labelColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular), .foregroundColor: color]
        (s as NSString).draw(in: rect, withAttributes: attrs)
    }
}

private final class FullScreenWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// Opens a measurement full screen on the tablet's own display, above the menu bar and
// any status bar (targets sit where they live), and brings the section back when done.
final class CalibrationSession {
    static let shared = CalibrationSession()
    static let panelName = "MD160UH"

    private var window: NSWindow?
    private var monitor: Any?
    fileprivate(set) var eraserNear = false
    /// Told when a measurement ends, with what to show in the section.
    var onFinish: ((String?) -> Void)?
    var active: Bool { window != nil }

    func start(_ make: () -> NSView) throws {
        guard !active else { return }
        guard let screen = NSScreen.screens.first(where: { $0.localizedName == Self.panelName }),
              abs(screen.frame.width-1920) < 1, abs(screen.frame.height-1080) < 1 else {
            throw NSError(domain: "Calibration", code: 3, userInfo: [NSLocalizedDescriptionKey:
                "A tela da mesa (\(Self.panelName), 1920 × 1080 pontos) não foi encontrada."])
        }
        NSApp.presentationOptions = [.hideMenuBar, .hideDock]
        let window = FullScreenWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = .screenSaver
        window.isReleasedWhenClosed = false
        let view = make()
        view.frame = NSRect(origin: .zero, size: screen.frame.size)
        window.contentView = view
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.tabletProximity]) { [weak self] event in
            self?.eraserNear = event.pointingDeviceType == .eraser; return event
        }
        self.window = window
        NSCursor.hide()
        window.makeKeyAndOrderFront(nil); window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    func finish(_ message: String? = nil) {
        guard let window else { return }
        self.window = nil
        window.orderOut(nil)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NSCursor.unhide()
        NSApp.presentationOptions = []
        onFinish?(message)
    }

    /// The app is quitting mid-measurement: undo the temporary settings and stop any
    /// recording, so the driver is never left half-calibrated.
    func abandon() {
        guard active else { return }
        _ = try? CalibrationScript.run("rollback")
        if FileManager.default.fileExists(atPath: CalibrationScript.session.appendingPathComponent("tilt-recording").path) {
            _ = try? CalibrationScript.run("tilt-record", "stop")
        }
        finish()
    }
}
