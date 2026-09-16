# Gestos XP-Pen

Two- and three-finger taps on the touchscreen of the XPPen Artist Ultra 16, sent as
keyboard shortcuts to Clip Studio Paint — by default undo (⌘Z) and redo (⇧⌘Z).

[Leia em português](README.pt-BR.md)

**Experimental.** Built for and used on one Artist Ultra 16 with Clip Studio Paint on
macOS. The interface is in Portuguese.

## How it behaves

- Shortcuts are editable; the defaults are `cmd+z` for two fingers and `shift+cmd+z` for
  three.
- **Sending is off whenever the app opens.** It can only be switched on after the
  touchscreen has actually been read and the mouse filter below is running.
- A shortcut is sent only while Clip Studio Paint is the frontmost app, and only for a
  gesture that also started while it was.
- It does not start at login, does not replace XPPen's XTouchDriver, does not take
  exclusive hold of the device, and does not touch OpenTabletDriver, the remote or any
  calibration.

### What counts as a tap

The gesture is recognised when every finger has lifted, and only if:

- two or three fingers touched, and never more than three;
- every finger landed within 0.10 s of the first;
- the whole touch lasted at most 0.35 s, with the full set of fingers down for at least
  25 ms;
- no finger moved more than 4 mm.

A drag, a long press, a single finger or a late finger is ignored. If fingers are
reported down but no data arrives for a second, the state is reset.

## The touchscreen

The touch controller is an eGalax USB device, `0eef:c300`, with two interfaces: a
standard one sending report `0x18` and a vendor one sending report `0x03`. In testing on
the hardware, only the vendor interface produced data. The app listens to both without
exclusive access and decodes the 10-byte contact records of either format, including
single-finger updates and releases in the vendor packets.

## The mouse filter

XTouchDriver also turns touches into mouse events, which in Clip Studio Paint caused
stray secondary clicks and switched the app over to mouse input. While sending is on and
Clip Studio Paint is in front, the app drops pointer events whose sending process is the
XTouchDriver executable.

- Pen events, events from any other process, and XTouchDriver's scroll and keyboard
  events are never filtered.
- A button's down and up events are always kept or dropped together, even when focus or
  the switch changes between them.
- The window counts the blocked events, so the filter can be checked on the hardware.
- XTouchDriver can still move the cursor directly with `CGWarpMouseCursorPosition`; that
  is not an event, so it cannot be filtered.

## Permissions

- **Input Monitoring**, to read the touchscreen.
- **Accessibility**, to send shortcuts and to filter mouse events.

The app only checks these; it never requests or changes them. Grant them in System
Settings → Privacy & Security. After a rebuild with an ad-hoc signature, macOS may need
the app removed and added again in both lists.

For diagnosis, the first 500 touchscreen packets after the app opens are written to
`~/Library/Logs/Gestos-XP-Pen-reports.log`. Only touchscreen packets are recorded, never
keystrokes.

## Hardware assumptions

| Where | Assumes |
|---|---|
| `App.swift` | Touch controller with USB vendor `0x0eef`, product `0xc300` |
| `App.swift` | Clip Studio Paint, bundle `jp.co.celsys.CLIPSTUDIOPAINT` |
| `Gesture.swift` | Coordinates `0…16383` across a `345 × 194 mm` panel |
| `TouchMouseFilter.swift` | XTouchDriver at `/Library/Application Support/PenDriver/XTouchDriver.app` |

## Build

From the repository root:

```sh
sh TouchGestures/build.sh
```

This builds `~/Applications/Gestos XP-Pen.app` for Apple Silicon.

## Tests

```sh
swiftc TouchGestures/Tests.swift TouchGestures/Gesture.swift -o /tmp/touch-gesture-tests
/tmp/touch-gesture-tests

swiftc TouchGestures/MouseFilterTests.swift TouchGestures/TouchMouseFilter.swift \
  -o /tmp/mouse-filter-tests
/tmp/mouse-filter-tests
```

They cover both packet formats, fingers released one at a time, two and three fingers,
fingers lifting at different moments, motion, long presses, single taps, late fingers,
resets, malformed reports, and keeping button pairs together in the mouse filter.

## Removal

Quit the app, remove it from Input Monitoring and Accessibility, and move
`Gestos XP-Pen.app` to the Trash.
