import Foundation

// Captured from the Artist Ultra 16 panel over DDC.
let artistUltra16 = "(prot(monitor)type(LCD)model(RTK)cmds(01 02 03 07 0C E3 F3)vcp(02 04 05 06 08 0B 0C 10 12 14(01 02 04 05 06 08 0B) 16 18 1A 52 60(01 03 04 0F 10 11 12) 87 AC AE B2 B6 C6 C8 CA CC(01 02 03 04 06 0A 0D) D6(01 04 05) DF FD FF)mswhql(1)asset_eep(40)mccs_ver(2.2))"

@main struct DisplayChecks {
 static func main() {
  // Request framing, checksummed against the 6E ^ 51 seed the panel expects.
  assert(DDC.readRequest(DDC.VCP.brightness) == [0x82,0x01,0x10,0xAC])
  assert(DDC.writeRequest(DDC.VCP.colorPreset,5) == [0x84,0x03,0x14,0x00,0x05,0xA9])
  assert(DDC.capabilitiesRequest(offset:0) == [0x83,0xF3,0x00,0x00,0x4F])
  assert(DDC.writeRequest(DDC.VCP.brightness,300) == [0x84,0x03,0x10,0x01,0x2C,0x85])

  // Reply parsing: preset 6500 K reported as current 5 of max 11.
  let reply:[UInt8] = [0x6E,0x88,0x02,0x00,0x14,0x00,0x00,0x0B,0x00,0x05,0x00,0x00]
  assert(DDC.parseReadReply(reply,code:DDC.VCP.colorPreset) == DDC.Reading(current:5,maximum:11))
  assert(DDC.parseReadReply(reply,code:DDC.VCP.brightness) == nil)          // answer for another code
  assert(DDC.parseReadReply(Array(reply.prefix(6)),code:DDC.VCP.colorPreset) == nil)  // truncated
  var failed = reply; failed[3] = 0x01
  assert(DDC.parseReadReply(failed,code:DDC.VCP.colorPreset) == nil)        // panel reported an error

  // Capability string arrives in offset-addressed chunks.
  let chunk:[UInt8] = [0x6E,0x86,0xE3,0x00,0x00,0x61,0x62,0x63,0x00]
  assert(DDC.parseCapabilitiesReply(chunk,offset:0) == [0x61,0x62,0x63])
  assert(DDC.parseCapabilitiesReply(chunk,offset:3) == nil)                 // stale chunk, wrong offset
  assert(DDC.parseCapabilitiesReply([0x6E,0x83,0xE3,0x00,0x10,0x00],offset:16) == [])  // end of string

  // The panel's own capabilities decide what the UI offers.
  let caps = DisplayCapabilities.parse(artistUltra16)
  assert(caps.model == "RTK")
  assert(caps.supportsColorPresets)
  assert(caps.values(for:DDC.VCP.colorPreset) == [0x01,0x02,0x04,0x05,0x06,0x08,0x0B])
  for code in [DDC.VCP.brightness,DDC.VCP.contrast,DDC.VCP.redGain,DDC.VCP.greenGain,DDC.VCP.blueGain,DDC.VCP.colorTemperature] {
   assert(caps.supports(code))
  }
  assert(!caps.supports(0x72))                                              // gamma: absent on this panel
  assert(caps.values(for:0x60) == [0x01,0x03,0x04,0x0F,0x10,0x11,0x12])     // nested list after a plain code
  assert(caps.values(for:0x1A).isEmpty)                                     // continuous control, no list

  // A panel that answers nothing useful must not crash the parser.
  let empty = DisplayCapabilities.parse("(prot(monitor)type(LCD))")
  assert(!empty.supportsColorPresets && empty.codes.isEmpty && empty.model == nil)
  assert(!DisplayCapabilities.parse("").supportsColorPresets)

  // Preset naming, including values outside the documented table.
  assert(ColorPreset.name(0x05) == "6500 K")
  assert(ColorPreset.name(0xF0) == "Preset F0")
  assert(ColorPreset.storesGains(0x0B) && !ColorPreset.storesGains(0x05))

  print("PASS: DDC framing, reply parsing, offset chunking, capability parsing, preset naming")
 }
}
