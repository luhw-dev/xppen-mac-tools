import Foundation

// A named set of pen settings. Deliberately not a snapshot of everything: the
// area mapping and the calibration filter are left out, so switching pens can
// never reinstall a stale calibration the way a whole-settings preset would.
struct PenProfile: Codable, Equatable, Identifiable {
    var name: String
    /// Which pen photo to show. Nil falls back to a drawn pen.
    var artwork: String?
    var curve: String = PressureCurve.json(PressureCurve.identity)
    var curveEnabled = false
    var tipThreshold: Double = 1
    var pressure = true
    var tilt = true
    var tipBinding: String?
    var eraserBinding: String?
    var penButtons: [String?] = []
    var id: String { name }
}

struct PenProfileFile: Codable, Equatable {
    var active: String?
    var profiles: [PenProfile] = []
}

enum PenProfiles {
    static let curveFilter = "XPPenTools.PressureCurve"
    static let curveProperty = "Curve points JSON"

    static var url: URL {
        let base = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("xppen/pens.json")
    }

    static func load(from url: URL = PenProfiles.url) -> PenProfileFile {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(PenProfileFile.self, from: data) else { return PenProfileFile() }
        return file
    }

    static func save(_ file: PenProfileFile, to url: URL = PenProfiles.url) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(file).write(to: url, options: .atomic)
    }

    /// Reads the pen settings the driver is using right now into a profile.
    /// `artwork` is passed back in rather than re-derived: updating a model from
    /// the current settings must not silently drop the photo chosen for it.
    static func capture(from document: OTDDocument, named name: String, artwork: String? = nil) -> PenProfile {
        PenProfile(name: name,
                   artwork: artwork,
                   curve: document.filterSetting(curveFilter, property: curveProperty)
                       ?? PressureCurve.json(PressureCurve.identity),
                   curveEnabled: document.filters.first { $0.path == curveFilter }?.enabled ?? false,
                   tipThreshold: document.tipThreshold,
                   pressure: !document.disablePressure,
                   tilt: !document.disableTilt,
                   tipBinding: document.tipBinding,
                   eraserBinding: document.eraserBinding,
                   penButtons: document.penButtons)
    }

    /// Writes a profile onto the driver settings, touching nothing else.
    ///
    /// A binding the profile does not carry is left exactly as it was. Clearing
    /// it instead would let a hand-written or older profile take the tip binding
    /// away, and a pen whose tip is bound to nothing no longer clicks — a bad way
    /// to find out, given a remote key can trigger this.
    static func apply(_ profile: PenProfile, to document: inout OTDDocument) {
        document.ensureFilter(path: curveFilter, defaults: [curveProperty: PressureCurve.json(PressureCurve.identity)])
        document.setFilterSetting(profile.curve, property: curveProperty, path: curveFilter)
        document.setFilterEnabled(profile.curveEnabled, path: curveFilter)
        document.setTipThreshold(profile.tipThreshold)
        document.setBindingFlag(!profile.pressure, key: "DisablePressure")
        document.setBindingFlag(!profile.tilt, key: "DisableTilt")
        if let tip = profile.tipBinding { document.setBinding(path: tip, at: "TipButton") }
        if let eraser = profile.eraserBinding { document.setBinding(path: eraser, at: "EraserButton") }
        for (index, binding) in profile.penButtons.enumerated() {
            guard let binding else { continue }
            document.setBinding(path: binding, at: "PenButtons", index: index)
        }
    }

    /// The profile after `name`, wrapping around — what a remote key cycles through.
    static func next(after name: String?, in profiles: [PenProfile]) -> PenProfile? {
        guard !profiles.isEmpty else { return nil }
        guard let name, let index = profiles.firstIndex(where: { $0.name == name }) else { return profiles[0] }
        return profiles[(index + 1) % profiles.count]
    }

    static func uniqueName(_ wanted: String, in profiles: [PenProfile]) -> String {
        guard profiles.contains(where: { $0.name == wanted }) else { return wanted }
        var counter = 2
        while profiles.contains(where: { $0.name == "\(wanted) \(counter)" }) { counter += 1 }
        return "\(wanted) \(counter)"
    }
}
