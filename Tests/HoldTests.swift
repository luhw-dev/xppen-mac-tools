import Foundation

@main struct HoldChecks {
    static func main() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data(#"{"buttons":{"BTN_9":{"type":"keystroke","keystroke":"space"},"BTN_8":{"type":"keystroke","keystroke":"space"},"BTN_1":{"type":"keystroke","keystroke":"cmd+z"}},"wheelModes":[{"name":"test","cw":{"type":"keystroke","keystroke":"space"},"ccw":{"type":"keystroke","keystroke":"b"}}]}"#.utf8))
        var sent: [String] = []
        let runner = ActionRunner(config: config) { key, down in
            sent.append("\(key.keyCode):\(down)")
        }
        var decoder = FrameDecoder()
        func frame(_ byte2: UInt8 = 0, _ byte3: UInt8 = 0, _ wheel: UInt8 = 0) {
            for event in decoder.decode(Data([2, 0xf0, byte2, byte3, 0, 0, 0, wheel, 0, 0])) {
                switch event {
                case .press(let b): runner.handlePress(b)
                case .release(let b): runner.handleRelease(b)
                case .wheel(let d): runner.handleWheel(d)
                default: break
                }
            }
        }
        frame(0, 1)
        assert(sent == ["49:true"], "K9 must hold Space, not tap it")
        frame(0, 1)
        assert(sent.count == 1, "Repeated full-state frames must not repeat keydown")
        frame(1, 1)
        assert(sent == ["49:true", "6:true", "6:false"], "Another shortcut must not release Space")
        frame()
        assert(sent.last == "49:false")
        sent.removeAll()
        frame(0x80, 1)
        frame(0, 1)
        assert(sent == ["49:true"], "Releasing one owner must not release another owner's Space")
        runner.releaseAll()
        runner.releaseAll()
        assert(sent == ["49:true", "49:false"], "Disconnect/reload cleanup must release once")
        decoder = FrameDecoder()
        sent.removeAll()
        frame(0, 1)
        frame()
        assert(sent == ["49:true", "49:false"], "K9 must work again after reconnect")
        sent.removeAll()
        frame(0, 0, 1)
        assert(sent == ["49:true", "49:false"], "Wheel actions must remain taps")
        print("PASS: K9 hold/release, repeated frames, simultaneous buttons, cleanup, reconnect, wheel taps")
    }
}
