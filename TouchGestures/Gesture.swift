import Foundation

struct Finger { let id: Int; let x: Double; let y: Double }

/// eGalax vendor packets used by XTouchDriver: 03 .. 36 13, records at
/// offset 4 with stride 10, number of records at offset 54. Each record
/// updates a contact; release records must remove it rather than be ignored.
struct VendorTouchDecoder {
    private var active: [Int: Finger] = [:]
    mutating func reset() { active.removeAll() }
    mutating func decode(_ b: [UInt8]) -> [Finger]? {
        guard b.count >= 55, b[0] == 3, b[2] == 0x36, b[3] == 0x13 else { return nil }
        guard b[54] <= 5 else { reset(); return nil }
        let count = Int(b[54])
        var seen: Set<Int> = []
        for i in 0..<count {
            let p = 4 + i*10, id = Int(b[5 + i*10])
            guard id < 10, seen.insert(id).inserted else { reset(); return nil }
            if b[p] == 0 { active.removeValue(forKey:id) }
            else {
                let x = Int(b[p+2]) | Int(b[p+3] & 0x3f) << 8
                let y = Int(b[p+4]) | Int(b[p+5] & 0x3f) << 8
                active[id] = Finger(id:id,x:Double(x)*345/16383,y:Double(y)*194/16383)
            }
        }
        if count == 0 { reset() }
        return active.values.sorted { $0.id < $1.id }
    }
}

/// Report 0x18, from the connected eGalax 0eef:c300 HID descriptor:
/// count, five 10-byte finger records, scan time, padding. Coordinates 0...16383.
enum TouchReport {
    static func decode(_ b: [UInt8]) -> [Finger]? {
        guard b.count >= 56, b[0] == 0x18, b[1] <= 5 else { return nil }
        var fingers: [Finger] = []
        for i in 0..<5 {
            let p = 2 + i * 10
            guard b[p] & 1 != 0 else { continue }
            let x = Int(b[p+2]) | Int(b[p+3]) << 8
            let y = Int(b[p+4]) | Int(b[p+5]) << 8
            guard x <= 16383, y <= 16383 else { return nil }
            fingers.append(Finger(id: Int(b[p+1]), x: Double(x)*345/16383, y: Double(y)*194/16383))
        }
        guard Set(fingers.map(\.id)).count == fingers.count else { return nil }
        return fingers
    }
}

struct TapRecognizer {
    private var started: Double?
    private var origin: [Int: Finger] = [:]
    private var peak = 0
    private var rejected = false
    private var peakTime: Double?

    mutating func reset() { self = TapRecognizer() }

    /// Recognize only short, stationary gestures after ALL fingers lift.
    mutating func update(_ fingers: [Finger], at time: Double) -> Int? {
        if fingers.isEmpty {
            defer { reset() }
            guard let start = started, let peakAt = peakTime,
                  !rejected, (2...3).contains(peak), time-start <= 0.35,
                  time-peakAt >= 0.025 else { return nil }
            return peak
        }
        if started == nil { started = time }
        if fingers.count > peak { peak = fingers.count; peakTime = time }
        if fingers.count > 3 || time - (started ?? time) > 0.35 { rejected = true }
        for finger in fingers {
            if let first = origin[finger.id] {
                if hypot(first.x-finger.x, first.y-finger.y) > 4 { rejected = true }
            } else {
                // New fingers arriving late are not part of a simultaneous tap.
                if time - (started ?? time) > 0.10 { rejected = true }
                origin[finger.id] = finger
            }
        }
        if origin.count > 3 { rejected = true }
        return nil
    }
}
