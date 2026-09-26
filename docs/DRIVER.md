# OpenTabletDriver as the driver

**Controle XP-Pen** does not drive the pen itself. OpenTabletDriver does, and the app is
the front-end for it. This is how the two fit together, and why the setup looks the way
it does.

## The window is the problem

OpenTabletDriver's UI holds its own copy of the settings in memory and writes that copy
out when it closes. Anything changed meanwhile — from the console client, from this app,
from a calibration script — is silently replaced by whatever the window was showing. On
this machine that cost a finished pen calibration once, and the loss only surfaced hours
later as "the accuracy feels off".

The fix is not to be careful. It is to never open the window:

```sh
./install-otd-daemon.sh
```

That runs `OpenTabletDriver.Daemon` as a login agent on its own, with no UI attached.
The pen works, the console client still answers, and nothing holds a stale copy of the
settings. Reopening the OpenTabletDriver window brings the hazard back, so the app
watches for it and says so in its status bar.

## How the app edits the driver

Through `OpenTabletDriver.Console`, the console client that ships inside the app bundle.
It talks to the running daemon over IPC, so edits apply to the live driver rather than
waiting for a restart. Every save is the same transaction:

1. `savesettings <tmp>` — the settings the daemon is running right now.
2. Change only the keys the edit touches, in place.
3. Check the calibration survives (below).
4. `loadsettings <tmp>` — the daemon applies it immediately.
5. `savedefaultsettings` — persist to `settings.json`.
6. Read `settings.json` back and check the calibration again.

Step 2 matters as much as the rest. The settings file carries plugin settings, keys from
OTD versions this app has never seen, and a second profile if you ever add one. The app
mutates the dictionary in place and never rebuilds it, so everything it does not
understand round-trips untouched.

## The calibration guard

The pen calibration lives inside a filter, as a settings string — nine measured points in
`LocalTabletFilters.FullCalibration`. It is the most expensive thing in the file: it takes
a measuring session to produce and nothing regenerates it.

So a save is refused outright if, compared to what was read at the start, any calibration
filter would disappear or come back with less stored data than it had. Switching a
calibration filter *off* is allowed — that is a real thing to want. Losing the points
never is.

Guarded filters: `LocalTabletFilters.FullCalibration`, `LocalTabletFilters.LeftCalibration`,
`LocalTabletFilters.RightCalibration`, `tilt_calibrate.TiltCalibration`.

Measuring a new calibration is still the separate
[otd-pen-calibration](https://github.com/luhw-dev/otd-pen-calibration) project's job; this
app only makes sure editing anything else cannot destroy the result.

## Areas are centred

OpenTabletDriver states an area by its centre, not its corner. A display area of
`1920x1080` at `<2472, 1620>` is the monitor whose top-left corner is `<1512, 1080>`.
`listdisplays`, by contrast, prints corners. The app converts between the two, and the
area maps it draws are in corner space.

Tablet areas are in millimetres of the physical surface; the full size comes from the
tablet configuration OpenTabletDriver ships (345.005 × 193.975 mm for the Artist Ultra 16).

## The pressure curve

OpenTabletDriver has no pressure curve of its own, so this repository ships one as a
filter plugin, `PressureCurve/`. Install it with `sh PressureCurve/build.sh` (needs the
.NET 8 SDK and an installed OpenTabletDriver to compile against) and restart the daemon.
Because it lives in the driver, the curve applies everywhere — Clip Studio, Krita, a
browser — not only inside apps that know about it.

The curve is a list of `[input, output]` points from `[0,0]` to `[1,1]`, interpolated with
**Fritsch-Carlson monotone cubic**. An ordinary cubic spline through hand-placed points
overshoots: ask for a hard ramp and the curve dips below the previous point on the way up,
so pressing harder briefly writes *lighter*. The monotone variant limits the tangents so
the curve can only move the way the points move.

The app draws the curve with the same algorithm, in `Float` rather than `Double`, so what
you see is what the driver will do. The two implementations are checked against each
other: `PressureCurve/tests` prints the table the plugin builds, and the Swift test suite
asserts the same values bit for bit. If either side drifts, the Swift tests fail.

## The tablet cannot tell two pens apart

Investigated on 19 September 2026, so it does not have to be investigated again.

The Artist Ultra 16 sends 14-byte reports. Byte 0 is the report id, byte 1 is the pen
state (`A0` hovering, `A1` tip down, bit `0x08` eraser), bytes 2-9 are position, pressure
and tilt, and bytes 10-13 carry nothing but a contact flag in byte 13. Across 5500 reports
from two different pens, only three pen states ever appeared and no byte varied by pen.

The software side agrees: OpenTabletDriver has an `IToolReport` with `RawToolID` and
`Serial` for exactly this, and only the Wacom Intuos parser implements it. The XP-Pen
parsers do not, because there is nothing to fill it with.

So the pen selector in the XP-Pen driver panel picks a pen *model* — it is choosing which
pressure curve to use, not detecting which of two identical pens is in your hand. Nothing
on macOS can do better with this hardware.

Pen models in the app work the same way, and are stored by the app rather than as
OpenTabletDriver presets. A preset is a snapshot of the *entire* settings file: one saved
before a recalibration would reinstall the old calibration points when applied months
later. A pen model carries only the curve, the tip threshold, the pressure and tilt
switches and the button bindings, so switching pens cannot reach the area mapping or the
calibration at all.

A binding a pen model does not carry is left alone rather than cleared. A pen whose tip is
bound to nothing stops clicking, and a remote key can trigger a switch, so the failure had
to be impossible rather than unlikely.

## What stays in OpenTabletDriver

Installing and removing plugins, and measuring a calibration. The app lists installed
filters and toggles them, but does not manage them. If you do open the window for that,
close it and run `./install-otd-daemon.sh` again afterwards.
