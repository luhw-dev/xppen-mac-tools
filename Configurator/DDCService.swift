import Foundation
import IOKit

typealias IOAVServiceRef = CFTypeRef

@_silgen_name("IOAVServiceCreateWithService")
func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> IOAVServiceRef?
@_silgen_name("IOAVServiceReadI2C")
func IOAVServiceReadI2C(_ service: IOAVServiceRef, _ chip: UInt32, _ offset: UInt32,
                        _ buffer: UnsafeMutableRawPointer?, _ size: UInt32) -> IOReturn
@_silgen_name("IOAVServiceWriteI2C")
func IOAVServiceWriteI2C(_ service: IOAVServiceRef, _ chip: UInt32, _ address: UInt32,
                         _ buffer: UnsafeMutableRawPointer?, _ size: UInt32) -> IOReturn

// macOS knows which panel is plugged into each DCP port; the AV service only
// knows its port. Bridging the two is what lets the picker say "MD160UH"
// instead of the scaler chip name the capability string reports.
enum DisplayIdentity {
    static func namesByRole() -> [String: String] {
        var map: [String: String] = [:]
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDisplayConnectionManager"), &iterator) == KERN_SUCCESS
        else { return map }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let connections = IORegistryEntryCreateCFProperty(entry, "ConnectionMapping" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [[String: Any]] else { continue }
            for connection in connections {
                if let role = connection["role"] as? String, let name = connection["ProductName"] as? String { map[role] = name }
            }
        }
        return map
    }

    // The AV service hangs somewhere under dispextN, which is the DCPEXTN role.
    static func role(of service: io_service_t) -> String? {
        var node = service
        IOObjectRetain(node)
        defer { IOObjectRelease(node) }
        for _ in 0..<12 {
            var buffer = [CChar](repeating: 0, count: 128)
            if IORegistryEntryGetName(node, &buffer) == KERN_SUCCESS {
                let text = String(cString: buffer)
                if let match = text.range(of: "dispext[0-9]+", options: .regularExpression) {
                    return "DCPEXT" + text[match].dropFirst("dispext".count)
                }
            }
            var parent = io_registry_entry_t()
            guard IORegistryEntryGetParentEntry(node, kIOServicePlane, &parent) == KERN_SUCCESS else { return nil }
            IOObjectRelease(node)
            node = parent
        }
        return nil
    }
}

// Every DDC transaction on the machine shares this queue. Two of them
// interleaving on the same panel corrupts the exchange, so reads from the
// store and writes from a dragged slider must never run side by side.
enum DDCQueue { static let shared = DispatchQueue(label: "local.xppen.ddc") }

// One external panel reachable over DDC. Every call here blocks for tens of
// milliseconds, so nothing in this type may be touched from the main thread.
final class DDCDisplay {
    let service: IOAVServiceRef
    let index: Int
    let name: String
    lazy var capabilities: DisplayCapabilities = DisplayCapabilities.parse(readCapabilities())

    private let settle: UInt32 = 60_000   // MCCS asks for 50 ms between transactions

    init(service: IOAVServiceRef, index: Int, name: String) {
        self.service = service; self.index = index; self.name = name
    }

    static func externalDisplays() -> [DDCDisplay] {
        var found: [DDCDisplay] = []
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS
        else { return found }
        defer { IOObjectRelease(iterator) }
        let names = DisplayIdentity.namesByRole()
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? String
            guard location == "External", let av = IOAVServiceCreateWithService(kCFAllocatorDefault, entry) else { continue }
            let name = DisplayIdentity.role(of: entry).flatMap { names[$0] } ?? ""
            found.append(DDCDisplay(service: av, index: found.count, name: name))
        }
        return found
    }

    private func write(_ packet: [UInt8]) -> Bool {
        var bytes = packet
        return IOAVServiceWriteI2C(service, DDC.chipAddress, DDC.dataAddress, &bytes, UInt32(bytes.count)) == KERN_SUCCESS
    }

    private func read(_ count: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: count)
        guard IOAVServiceReadI2C(service, DDC.chipAddress, DDC.dataAddress, &bytes, UInt32(count)) == KERN_SUCCESS
        else { return nil }
        return bytes
    }

    // DDC drops transactions now and then; a couple of retries is normal practice.
    func get(_ code: UInt8, attempts: Int = 3) -> DDC.Reading? {
        for _ in 0..<attempts {
            guard write(DDC.readRequest(code)) else { continue }
            usleep(settle)
            if let reply = read(12), let reading = DDC.parseReadReply(reply, code: code) { return reading }
            usleep(settle)
        }
        return nil
    }

    @discardableResult func set(_ code: UInt8, _ value: Int) -> Bool {
        let ok = write(DDC.writeRequest(code, value))
        usleep(settle)
        return ok
    }

    func readCapabilities() -> String {
        var payload = [UInt8](), offset = 0
        while offset < 4096 {
            guard write(DDC.capabilitiesRequest(offset: offset)) else { break }
            usleep(settle)
            guard let reply = read(64), let chunk = DDC.parseCapabilitiesReply(reply, offset: offset), !chunk.isEmpty
            else { break }
            payload += chunk
            offset += chunk.count
        }
        return String(decoding: payload, as: UTF8.self)
    }
}

// Sliders fire far faster than DDC can answer. Keep only the newest value per
// code and let the serial queue catch up, so dragging never queues a backlog.
final class DDCWriteCoalescer {
    private let queue = DDCQueue.shared
    private let lock = NSLock()
    private var desired: [UInt8: Int] = [:]
    private var running: Set<UInt8> = []

    func submit(_ code: UInt8, _ value: Int, to display: DDCDisplay, done: (() -> Void)? = nil) {
        lock.lock()
        desired[code] = value
        let alreadyRunning = running.contains(code)
        if !alreadyRunning { running.insert(code) }
        lock.unlock()
        guard !alreadyRunning else { return }
        queue.async { [weak self] in
            guard let self else { return }
            while true {
                self.lock.lock()
                guard let next = self.desired.removeValue(forKey: code) else {
                    self.running.remove(code); self.lock.unlock()
                    if let done { DispatchQueue.main.async(execute: done) }
                    return
                }
                self.lock.unlock()
                display.set(code, next)
            }
        }
    }
}
