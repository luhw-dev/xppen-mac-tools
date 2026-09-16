import Foundation
@main struct Tests {
    static func main() {
        let a = Finger(id:1,x:20,y:20), b = Finger(id:2,x:40,y:20), c = Finger(id:3,x:60,y:20)
        var r = TapRecognizer()
        assert(r.update([a,b],at:0) == nil)
        assert(r.update([],at:0.1) == 2)
        assert(r.update([a],at:1) == nil)
        assert(r.update([a,b,c],at:1.04) == nil)
        assert(r.update([a,b],at:1.1) == nil)
        assert(r.update([],at:1.15) == 3)
        _ = r.update([a,b],at:2)
        _ = r.update([Finger(id:1,x:27,y:20),b],at:2.1)
        assert(r.update([],at:2.2) == nil)
        _ = r.update([a,b],at:3)
        assert(r.update([],at:3.5) == nil)
        _ = r.update([a],at:4)
        assert(r.update([],at:4.1) == nil)
        _ = r.update([a,b],at:5); r.reset()
        assert(r.update([],at:5.1) == nil)
        _ = r.update([a],at:6); _ = r.update([a,b],at:6.2)
        assert(r.update([],at:6.3) == nil)
        assert(TouchReport.decode([0x18]) == nil)
        var report = Array(repeating:UInt8(0),count:64)
        report[0] = 0x18; report[1] = 2
        report[2] = 1; report[3] = 1; report[4] = 255; report[5] = 63
        report[12] = 1; report[13] = 2
        let contacts = TouchReport.decode(report)!
        assert(contacts.count == 2 && contacts[0].x == 345)
        report[13] = 1
        assert(TouchReport.decode(report) == nil)
        var vendor = VendorTouchDecoder()
        var packet = Array(repeating:UInt8(0),count:64)
        packet[0] = 3; packet[2] = 0x36; packet[3] = 0x13; packet[54] = 2
        packet[4] = 1; packet[5] = 1; packet[14] = 1; packet[15] = 2
        assert(vendor.decode(packet)?.count == 2)
        packet[54] = 1; packet[4] = 0
        assert(vendor.decode(packet)?.map(\.id) == [2])
        packet[5] = 2
        assert(vendor.decode(packet)?.isEmpty == true)
        packet[54] = 6
        assert(vendor.decode(packet) == nil)
        print("PASS: vendor packet contacts and independent releases")
        print("PASS: two/three fingers, staggered lift, motion, long press, single tap, reset, late contact, report validation")
    }
}
