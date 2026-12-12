import Foundation

// Drives OpenTabletDriver through its console client, which talks to the running
// daemon over IPC. Everything here blocks; keep it off the main thread.
enum OTDClient {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static let tabletName = "XP-Pen Artist Ultra 16"
    static let daemonAgent = "local.xppen.otd-daemon"
    // Restarting XTouchDriver makes the Artist re-enumerate on USB, which clears the
    // stuck "pen still pressed" state that restarting OTD alone does not.
    static let touchAgent = "dev.luhw.xtouchdriver"

    // $OTD_CLI first, then the usual installs, including the version-named folders
    // this machine uses (~/Applications/OTD-test-0.6.7/).
    static func locateConsole() -> URL? {
        let suffix = "OpenTabletDriver.app/Contents/MacOS/OpenTabletDriver.Console"
        if let override = ProcessInfo.processInfo.environment["OTD_CLI"] {
            let url = URL(fileURLWithPath: override)
            return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [URL(fileURLWithPath: "/Applications").appendingPathComponent(suffix),
                          home.appendingPathComponent("Applications").appendingPathComponent(suffix)]
        let versioned = (try? FileManager.default.contentsOfDirectory(at: home.appendingPathComponent("Applications"),
                                                                     includingPropertiesForKeys: nil)) ?? []
        candidates += versioned.sorted { $0.path > $1.path }.map { $0.appendingPathComponent(suffix) }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    @discardableResult
    static func run(_ arguments: [String], timeout: TimeInterval = 20) throws -> String {
        guard let console = locateConsole() else {
            throw Failure(message: "O OpenTabletDriver não foi encontrado. Instale-o ou aponte OTD_CLI para o console dele.")
        }
        let process = Process()
        process.executableURL = console
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out; process.standardError = err
        try process.run()

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { usleep(50_000) }
        if process.isRunning { process.terminate(); throw Failure(message: "O OpenTabletDriver não respondeu a tempo.") }

        let output = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errors = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let combined = output + errors
        if process.terminationStatus != 0 || combined.lowercased().contains("exception") {
            throw Failure(message: combined.isEmpty ? "O OpenTabletDriver recusou o comando." : combined)
        }
        return output
    }

    static func processRunning(_ pattern: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        process.arguments = ["-f", pattern]
        process.standardOutput = Pipe(); process.standardError = Pipe()
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// Kills and relaunches the daemon through its LaunchAgent (the same command the
    /// notes recommend after rearranging monitors), then waits for it to come back.
    static func restartDaemon() throws {
        kickstart(touchAgent) // optional: machines without this agent just restart OTD
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(daemonAgent)"]
        let err = Pipe()
        process.standardOutput = Pipe(); process.standardError = err
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw Failure(message: "Não consegui reiniciar o driver (\(daemonAgent)). \(detail)")
        }
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            usleep(300_000)
            if daemonRunning, (try? run(["listfilters"], timeout: 5)) != nil { return }
        }
        throw Failure(message: "O driver foi reiniciado mas ainda não respondeu.")
    }

    @discardableResult
    static func kickstart(_ label: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(label)"]
        process.standardOutput = Pipe(); process.standardError = Pipe()
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static var daemonRunning: Bool { processRunning("OpenTabletDriver.Daemon") }
    // The OTD window keeps its own copy of the settings and writes it on exit,
    // which is exactly how a calibration gets silently overwritten.
    static var windowRunning: Bool { processRunning("OpenTabletDriver.UX") }

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenTabletDriver/settings.json")
    }

    // MARK: the safe edit transaction

    /// Reads the settings the daemon is running right now.
    static func snapshot() throws -> OTDDocument {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("otd-snapshot-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try run(["savesettings", temporary.path])
        let data = try Data(contentsOf: temporary)
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let document = OTDDocument(raw: raw, tablet: tabletName)
        else { throw Failure(message: "A configuração do OpenTabletDriver não trouxe um perfil para \(tabletName).") }
        return document
    }

    /// Applies an edited document to the running daemon and persists it, refusing
    /// anything that would cost the calibration, and confirming it landed on disk.
    static func commit(_ edited: OTDDocument, verifying baseline: OTDDocument) throws {
        try OTDGuard.checkCalibrationSurvives(before: baseline, after: edited)
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("otd-commit-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let data = try JSONSerialization.data(withJSONObject: edited.raw, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: temporary, options: .atomic)
        try run(["loadsettings", temporary.path])
        try run(["savedefaultsettings"])

        let written = try Data(contentsOf: settingsURL)
        guard let raw = try JSONSerialization.jsonObject(with: written) as? [String: Any],
              let saved = OTDDocument(raw: raw, tablet: tabletName)
        else { throw Failure(message: "As configurações foram aplicadas, mas o arquivo salvo não pôde ser lido de volta.") }
        try OTDGuard.checkCalibrationSurvives(before: baseline, after: saved)
    }

    // MARK: catalogue

    static func filterNames() -> [String: String] {
        guard let output = try? run(["listfilters"]) else { return [:] }
        return Dictionary(OTDParse.listing(output).map { ($0.path, $0.name) }, uniquingKeysWith: { a, _ in a })
    }
    static func bindingTypes() -> [OTDParse.Listed] {
        guard let output = try? run(["listbindings"]) else { return [] }
        return OTDParse.listing(output)
    }
    static func displays() -> [OTDParse.Screen] {
        guard let output = try? run(["listdisplays"]) else { return [] }
        return OTDParse.displays(output)
    }

    /// The tablet's physical size, from the configuration OTD shipped for it.
    static func tabletSize() -> (width: Double, height: Double)? {
        let directory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenTabletDriver/Configurations")
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return nil }
        for file in files where file.lastPathComponent.contains("Artist Ultra 16") {
            guard let data = try? Data(contentsOf: file),
                  let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let specifications = raw["Specifications"] as? [String: Any],
                  let digitizer = specifications["Digitizer"] as? [String: Any],
                  let width = (digitizer["Width"] as? NSNumber)?.doubleValue,
                  let height = (digitizer["Height"] as? NSNumber)?.doubleValue
            else { continue }
            return (width, height)
        }
        return nil
    }
}
