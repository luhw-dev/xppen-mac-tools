import Foundation

// DDC/CI over I2C, as spoken by the Artist Ultra 16 panel (MCCS 2.2).
// Pure packet logic, no IOKit: the CI machines have no panel to answer.
enum DDC {
    static let chipAddress: UInt32 = 0x37
    static let dataAddress: UInt32 = 0x51
    static let hostAddress: UInt8 = 0x51
    static let displayAddress: UInt8 = 0x6E

    enum VCP {
        static let colorTemperature: UInt8 = 0x0C
        static let brightness: UInt8 = 0x10
        static let contrast: UInt8 = 0x12
        static let colorPreset: UInt8 = 0x14
        static let redGain: UInt8 = 0x16
        static let greenGain: UInt8 = 0x18
        static let blueGain: UInt8 = 0x1A
        static let capabilities: UInt8 = 0xF3
    }

    struct Reading: Equatable { let current: Int; let maximum: Int }

    static func checksum(_ payload: [UInt8]) -> UInt8 {
        payload.reduce(displayAddress ^ hostAddress) { $0 ^ $1 }
    }

    static func readRequest(_ code: UInt8) -> [UInt8] {
        var packet: [UInt8] = [0x82, 0x01, code]; packet.append(checksum(packet)); return packet
    }

    static func writeRequest(_ code: UInt8, _ value: Int) -> [UInt8] {
        var packet: [UInt8] = [0x84, 0x03, code, UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
        packet.append(checksum(packet)); return packet
    }

    static func capabilitiesRequest(offset: Int) -> [UInt8] {
        var packet: [UInt8] = [0x83, VCP.capabilities, UInt8((offset >> 8) & 0xFF), UInt8(offset & 0xFF)]
        packet.append(checksum(packet)); return packet
    }

    // 6E 88 02 <result> <code> <type> <maxHi> <maxLo> <curHi> <curLo> <checksum>
    static func parseReadReply(_ bytes: [UInt8], code: UInt8) -> Reading? {
        guard bytes.count >= 10, bytes[2] == 0x02, bytes[3] == 0x00, bytes[4] == code else { return nil }
        return Reading(current: Int(bytes[8]) << 8 | Int(bytes[9]),
                       maximum: Int(bytes[6]) << 8 | Int(bytes[7]))
    }

    // 6E <0x80|length> E3 <offsetHi> <offsetLo> <payload…> <checksum>
    // Returns the payload, or an empty array once the panel runs out of string.
    static func parseCapabilitiesReply(_ bytes: [UInt8], offset: Int) -> [UInt8]? {
        guard bytes.count >= 5, bytes[2] == 0xE3 else { return nil }
        let length = Int(bytes[1] & 0x7F)
        guard length > 3 else { return [] }
        guard Int(bytes[3]) << 8 | Int(bytes[4]) == offset else { return nil }
        let end = 5 + (length - 3)
        guard bytes.count >= end else { return nil }
        return Array(bytes[5..<end])
    }
}

// The parsed capability string, which is what tells us the presets this
// particular panel really has — rather than assuming the MCCS defaults.
struct DisplayCapabilities: Equatable {
    let raw: String
    let model: String?
    let codes: Set<UInt8>
    let discreteValues: [UInt8: [UInt8]]

    func supports(_ code: UInt8) -> Bool { codes.contains(code) }
    func values(for code: UInt8) -> [UInt8] { discreteValues[code] ?? [] }
    var supportsColorPresets: Bool { !values(for: DDC.VCP.colorPreset).isEmpty }

    static func parse(_ raw: String) -> DisplayCapabilities {
        let (codes, discrete) = parseVCP(section("vcp", in: raw) ?? "")
        return DisplayCapabilities(raw: raw, model: section("model", in: raw), codes: codes, discreteValues: discrete)
    }

    // Grabs name(...) honouring nested parentheses, which vcp(...) is full of.
    static func section(_ name: String, in raw: String) -> String? {
        guard let start = raw.range(of: name + "(") else { return nil }
        var depth = 1, out = "", i = start.upperBound
        while i < raw.endIndex {
            let ch = raw[i]
            if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1; if depth == 0 { return out } }
            out.append(ch); i = raw.index(after: i)
        }
        return nil
    }

    // "10 12 14(01 02 05) 16" -> codes {10,12,14,16}, discrete {14: [01,02,05]}
    static func parseVCP(_ text: String) -> (Set<UInt8>, [UInt8: [UInt8]]) {
        var codes = Set<UInt8>(), discrete = [UInt8: [UInt8]]()
        var token = "", inner: String?, owner: UInt8?
        func flush() { if let v = UInt8(token, radix: 16) { codes.insert(v) }; token = "" }
        for ch in text {
            if inner != nil {
                if ch == ")" {
                    if let owner { discrete[owner] = inner!.split(separator: " ").compactMap { UInt8($0, radix: 16) } }
                    inner = nil; owner = nil
                } else { inner!.append(ch) }
            } else if ch == "(" {
                owner = UInt8(token, radix: 16); flush(); inner = ""
            } else if ch == " " { flush() } else { token.append(ch) }
        }
        flush()
        return (codes, discrete)
    }
}

// MCCS 2.2 names for VCP 0x14. The panel reports which of these it actually has.
enum ColorPreset {
    static let catalogue: [UInt8: (name: String, note: String)] = [
        0x01: ("sRGB", "Padrão da web e da maioria dos apps"),
        0x02: ("Nativo do painel", "Sem correção — gama completa do LCD"),
        0x03: ("4000 K", "Bem quente"),
        0x04: ("5000 K", "Quente, referência de impressão"),
        0x05: ("6500 K", "Luz do dia — referência para arte digital"),
        0x06: ("7500 K", "Levemente frio"),
        0x07: ("8200 K", "Frio"),
        0x08: ("9300 K", "Bem frio, azulado"),
        0x09: ("10000 K", "Muito frio"),
        0x0A: ("11500 K", "Extremamente frio"),
        0x0B: ("Personalizado 1", "Guarda os ganhos de R, G e B abaixo"),
        0x0C: ("Personalizado 2", "Guarda os ganhos de R, G e B abaixo"),
        0x0D: ("Personalizado 3", "Guarda os ganhos de R, G e B abaixo")
    ]
    static func name(_ value: UInt8) -> String { catalogue[value]?.name ?? String(format: "Preset %02X", value) }
    static func note(_ value: UInt8) -> String { catalogue[value]?.note ?? "Preset não documentado neste painel" }
    static func storesGains(_ value: UInt8) -> Bool { value >= 0x0B && value <= 0x0D }
}
