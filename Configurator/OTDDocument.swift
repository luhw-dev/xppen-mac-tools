import Foundation

// OpenTabletDriver states an area by its CENTRE, not its corner: a display area
// of 1920x1080 at <2472, 1620> is the monitor whose top-left is <1512, 1080>.
struct OTDArea: Equatable {
    var width = 0.0, height = 0.0, x = 0.0, y = 0.0, rotation = 0.0
    var left: Double { x - width / 2 }
    var top: Double { y - height / 2 }
    static func covering(width: Double, height: Double, left: Double = 0, top: Double = 0) -> OTDArea {
        OTDArea(width: width, height: height, x: left + width / 2, y: top + height / 2, rotation: 0)
    }
}

struct OTDFilter: Identifiable, Equatable {
    let path: String
    var enabled: Bool
    var settingsPayload: Int          // characters of stored settings — the calibration's points
    var name: String
    var id: String { path }
    var isCalibration: Bool { OTDDocument.calibrationFilters.contains(path) }
}

// A whole OTD settings file. Every accessor mutates the dictionary in place so
// that keys this app has never heard of survive a round trip untouched — OTD
// ships new settings between versions, and the calibration plugins store theirs
// in here too.
struct OTDDocument {
    static let calibrationFilters: Set<String> = [
        "LocalTabletFilters.FullCalibration",
        "LocalTabletFilters.LeftCalibration",
        "LocalTabletFilters.RightCalibration",
        "tilt_calibrate.TiltCalibration"
    ]

    private(set) var raw: [String: Any]
    let tablet: String

    init?(raw: [String: Any], tablet: String) {
        guard let profiles = raw["Profiles"] as? [[String: Any]],
              profiles.contains(where: { $0["Tablet"] as? String == tablet }) else { return nil }
        self.raw = raw; self.tablet = tablet
    }

    // MARK: reading

    var profile: [String: Any] {
        (raw["Profiles"] as? [[String: Any]])?.first { $0["Tablet"] as? String == tablet } ?? [:]
    }
    private var absolute: [String: Any] { profile["AbsoluteModeSettings"] as? [String: Any] ?? [:] }
    private var bindings: [String: Any] { profile["Bindings"] as? [String: Any] ?? [:] }

    var outputMode: String { (profile["OutputMode"] as? [String: Any])?["Path"] as? String ?? "" }
    var isAbsolute: Bool { outputMode.hasSuffix("AbsoluteMode") }

    var displayArea: OTDArea { Self.area(absolute["Display"]) }
    var tabletArea: OTDArea { Self.area(absolute["Tablet"]) }
    var enableClipping: Bool { absolute["EnableClipping"] as? Bool ?? false }
    var enableAreaLimiting: Bool { absolute["EnableAreaLimiting"] as? Bool ?? false }
    var lockAspectRatio: Bool { absolute["LockAspectRatio"] as? Bool ?? false }

    var tipThreshold: Double { bindings["TipActivationThreshold"] as? Double ?? 0 }
    var disablePressure: Bool { bindings["DisablePressure"] as? Bool ?? false }
    var disableTilt: Bool { bindings["DisableTilt"] as? Bool ?? false }
    var tipBinding: String? { (bindings["TipButton"] as? [String: Any])?["Path"] as? String }
    var eraserBinding: String? { (bindings["EraserButton"] as? [String: Any])?["Path"] as? String }
    var penButtons: [String?] {
        (bindings["PenButtons"] as? [Any] ?? []).map { ($0 as? [String: Any])?["Path"] as? String }
    }

    var filters: [OTDFilter] {
        (profile["Filters"] as? [[String: Any]] ?? []).map { entry in
            let settings = entry["Settings"] as? [[String: Any]] ?? []
            return OTDFilter(path: entry["Path"] as? String ?? "",
                             enabled: entry["Enable"] as? Bool ?? false,
                             settingsPayload: settings.reduce(0) { $0 + String(describing: $1["Value"] ?? "").count },
                             name: entry["Path"] as? String ?? "")
        }
    }

    private static func area(_ value: Any?) -> OTDArea {
        guard let d = value as? [String: Any] else { return OTDArea() }
        func n(_ key: String) -> Double { (d[key] as? NSNumber)?.doubleValue ?? 0 }
        return OTDArea(width: n("Width"), height: n("Height"), x: n("X"), y: n("Y"), rotation: n("Rotation"))
    }

    // MARK: writing — always in place, never rebuilt

    private mutating func editProfile(_ body: (inout [String: Any]) -> Void) {
        guard var profiles = raw["Profiles"] as? [[String: Any]],
              let index = profiles.firstIndex(where: { $0["Tablet"] as? String == tablet }) else { return }
        body(&profiles[index])
        raw["Profiles"] = profiles
    }

    private mutating func editAbsolute(_ body: (inout [String: Any]) -> Void) {
        editProfile { profile in
            var settings = profile["AbsoluteModeSettings"] as? [String: Any] ?? [:]
            body(&settings)
            profile["AbsoluteModeSettings"] = settings
        }
    }

    private mutating func editBindings(_ body: (inout [String: Any]) -> Void) {
        editProfile { profile in
            var settings = profile["Bindings"] as? [String: Any] ?? [:]
            body(&settings)
            profile["Bindings"] = settings
        }
    }

    mutating func setArea(_ area: OTDArea, key: String) {
        editAbsolute { settings in
            var target = settings[key] as? [String: Any] ?? [:]
            target["Width"] = area.width; target["Height"] = area.height
            target["X"] = area.x; target["Y"] = area.y; target["Rotation"] = area.rotation
            settings[key] = target
        }
    }
    mutating func setDisplayArea(_ area: OTDArea) { setArea(area, key: "Display") }
    mutating func setTabletArea(_ area: OTDArea) { setArea(area, key: "Tablet") }

    mutating func setFlag(_ value: Bool, key: String) { editAbsolute { $0[key] = value } }
    mutating func setBindingFlag(_ value: Bool, key: String) { editBindings { $0[key] = value } }
    mutating func setTipThreshold(_ value: Double) { editBindings { $0["TipActivationThreshold"] = value } }

    // Replacing a binding keeps whatever else the entry carried (its Settings).
    mutating func setBinding(path: String?, at key: String, index: Int? = nil) {
        editBindings { bindings in
            func rebuilt(_ existing: Any?) -> Any? {
                guard let path else { return nil }
                var entry = existing as? [String: Any] ?? [:]
                entry["Path"] = path
                if entry["Settings"] == nil { entry["Settings"] = [] }
                if entry["Enable"] == nil { entry["Enable"] = true }
                return entry
            }
            if let index {
                var list = bindings[key] as? [Any] ?? []
                while list.count <= index { list.append(NSNull()) }
                list[index] = rebuilt(list[index] is NSNull ? nil : list[index]) ?? NSNull()
                bindings[key] = list
            } else {
                bindings[key] = rebuilt(bindings[key]) ?? NSNull()
            }
        }
    }

    // Only the Enable flag moves. The filter's stored Settings — the calibration's
    // nine points among them — are never rewritten from here.
    mutating func setFilterEnabled(_ enabled: Bool, path: String) {
        editProfile { profile in
            var list = profile["Filters"] as? [[String: Any]] ?? []
            guard let index = list.firstIndex(where: { $0["Path"] as? String == path }) else { return }
            list[index]["Enable"] = enabled
            profile["Filters"] = list
        }
    }

    /// A value stored inside a filter, such as the pressure curve's points.
    func filterSetting(_ path: String, property: String) -> String? {
        guard let entry = (profile["Filters"] as? [[String: Any]])?.first(where: { $0["Path"] as? String == path }),
              let settings = entry["Settings"] as? [[String: Any]],
              let match = settings.first(where: { $0["Property"] as? String == property })
        else { return nil }
        return match["Value"] as? String
    }

    mutating func setFilterSetting(_ value: String, property: String, path: String) {
        editProfile { profile in
            var list = profile["Filters"] as? [[String: Any]] ?? []
            guard let index = list.firstIndex(where: { $0["Path"] as? String == path }) else { return }
            var settings = list[index]["Settings"] as? [[String: Any]] ?? []
            if let slot = settings.firstIndex(where: { $0["Property"] as? String == property }) {
                settings[slot]["Value"] = value
            } else {
                settings.append(["Property": property, "Value": value])
            }
            list[index]["Settings"] = settings
            profile["Filters"] = list
        }
    }

    /// Adds a filter the profile has never carried — a plugin installed after the
    /// profile was written is not in the list until something puts it there.
    mutating func ensureFilter(path: String, defaults: [String: String] = [:]) {
        guard !filters.contains(where: { $0.path == path }) else { return }
        editProfile { profile in
            var list = profile["Filters"] as? [[String: Any]] ?? []
            list.append(["Path": path, "Enable": false,
                         "Settings": defaults.map { ["Property": $0.key, "Value": $0.value] }])
            profile["Filters"] = list
        }
    }

    mutating func setOutputMode(_ path: String) {
        editProfile { profile in
            var mode = profile["OutputMode"] as? [String: Any] ?? [:]
            mode["Path"] = path
            if mode["Settings"] == nil { mode["Settings"] = [] }
            if mode["Enable"] == nil { mode["Enable"] = true }
            profile["OutputMode"] = mode
        }
    }
}

// The one rule that matters: an edit may switch a calibration filter off, but it
// may never make the filter — or the points stored inside it — disappear.
enum OTDGuard {
    struct Violation: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func checkCalibrationSurvives(before: OTDDocument, after: OTDDocument) throws {
        let kept = Dictionary(uniqueKeysWithValues: after.filters.map { ($0.path, $0) })
        for filter in before.filters where filter.isCalibration {
            guard let now = kept[filter.path] else {
                throw Violation(message: "A edição removeria o filtro de calibragem \(filter.path). Nada foi salvo.")
            }
            guard now.settingsPayload >= filter.settingsPayload else {
                throw Violation(message: "A edição encolheria os dados guardados em \(filter.path) de \(filter.settingsPayload) para \(now.settingsPayload) caracteres. Nada foi salvo.")
            }
        }
    }
}

// Parsers for the console client's output. Pure, so CI can cover them on a
// machine where OpenTabletDriver is not installed.
enum OTDParse {
    struct Listed: Equatable { let path: String; let name: String }

    // "OpenTabletDriver.Desktop.Binding.KeyBinding [Key Binding]"
    static func listing(_ output: String) -> [Listed] {
        output.split(separator: "\n").compactMap { line in
            let text = line.trimmingCharacters(in: .whitespaces)
            guard let open = text.lastIndex(of: "["), let close = text.lastIndex(of: "]"), open < close else { return nil }
            let path = String(text[text.startIndex..<open]).trimmingCharacters(in: .whitespaces)
            guard !path.isEmpty else { return nil }
            return Listed(path: path, name: String(text[text.index(after: open)..<close]))
        }
    }

    // "1: Display 1 (1920x1080@<1512, 0>)" — the coordinates here are the corner.
    struct Screen: Equatable { let index: Int; let name: String; let area: OTDArea }
    static func displays(_ output: String) -> [Screen] {
        output.split(separator: "\n").compactMap { line in
            let text = String(line).trimmingCharacters(in: .whitespaces)
            guard let colon = text.firstIndex(of: ":"), let index = Int(text[text.startIndex..<colon]),
                  let open = text.lastIndex(of: "("), let close = text.lastIndex(of: ")"), open < close
            else { return nil }
            let name = String(text[text.index(after: colon)..<open]).trimmingCharacters(in: .whitespaces)
            let body = String(text[text.index(after: open)..<close])
            let numbers = body.split(whereSeparator: { !"0123456789-.".contains($0) }).compactMap { Double($0) }
            guard numbers.count >= 4 else { return nil }
            return Screen(index: index, name: name,
                          area: .covering(width: numbers[0], height: numbers[1], left: numbers[2], top: numbers[3]))
        }
    }
}
