import CoreGraphics

@main struct MouseFilterTests {
    static func main() {
        let f = TouchMouseFilter()
        assert(f.filterDecision(.rightMouseDown, button: 1, active: true))
        assert(f.filterDecision(.rightMouseUp, button: 1, active: false))
        assert(!f.filterDecision(.leftMouseDown, button: 0, active: false))
        assert(!f.filterDecision(.leftMouseDragged, button: 0, active: true))
        assert(!f.filterDecision(.leftMouseUp, button: 0, active: true))
        assert(f.filterDecision(.mouseMoved, button: 0, active: true))
        assert(!f.filterDecision(.mouseMoved, button: 0, active: false))
        assert(f.filterDecision(.leftMouseDown, button: 0, active: true))
        assert(f.filterDecision(.leftMouseDragged, button: 0, active: false))
        assert(f.filterDecision(.leftMouseUp, button: 0, active: false))
        print("PASS: pointer filtering, matched button pairs across focus/toggle changes")
    }
}
