# Controle XP-Pen

A visual editor for the ack05d configuration: click a key on a drawing of the remote and
choose what it does, instead of editing `config.json` by hand. A second section controls
the tablet panel's own colour settings, which the XP-Pen driver panel used to own.

[Leia em português](README.pt-BR.md)

The interface is in Portuguese.

## What it does

- **Keys K1–K10, the dial and its centre button** — click one to edit its action:
  a keyboard shortcut (recorded by pressing it), cycling the wheel modes, a media key,
  showing the battery, nothing, or an advanced shell command.
- **Wheel modes** — edit, add, remove and reorder them. The order is the one the
  *cycle wheel modes* action steps through.
- **Orientation** — rotates only the drawing of the remote (0°, 90°, 180°, 270°) to match
  how it sits on your desk. The driver is not affected.
- **Save** (⌘S) writes the file. The driver checks it every 1.5 seconds and applies the
  change on its own; there is nothing to restart.
- **Reload** discards unsaved edits, after asking.

## Tela — the panel's colour settings

The Artist Ultra 16 answers DDC/CI (MCCS 2.2) over its USB-C link, so the settings that
lived in the XP-Pen driver panel are reachable without it.

- **Colour preset** — the app asks the panel which presets it has, rather than assuming
  the MCCS defaults. The Artist Ultra 16 reports sRGB, panel native, 5000 K, 6500 K,
  7500 K, 9300 K and one editable Custom slot.
- **Brightness, contrast and the red, green and blue gains** — sliders, read from the
  panel at launch. Gains belong to the preset in use: pick a Custom preset to keep
  your own.
- **Panel picker** — an ordinary external monitor answers DDC too, so the app names each
  panel by its product name and opens on the tablet, remembering any other choice.
- **Back to how it was** restores everything to the values read when the app opened.

These values live in the panel's own memory, so they survive a reboot and follow the
tablet to another computer. They are independent of the macOS colour profile; the two
stack. Changing a preset makes the panel reload the gains stored in it, so the sliders
are re-read afterwards.

Nothing here is written to `config.json` — the panel is the storage.

## The driver — Área, Caneta, Filtros

OpenTabletDriver drives the pen; these three sections are its front-end. Edits are held
until you press **Salvar alterações**, then applied to the running driver and persisted in
one transaction. See [docs/DRIVER.md](../docs/DRIVER.md) for how that works and why the
OpenTabletDriver window should stay closed.

- **Área** — the output mode, the part of the tablet surface that responds, and where it
  points on the desktop, each drawn to scale. Areas are entered by centre, the way
  OpenTabletDriver states them. Shortcuts fill in the whole tablet or a whole display.
  Clipping, ignoring reports outside the area, and locking the aspect ratio live here too.
- **Caneta** — the pressure curve, a live pressure reading, and what each part of the pen
  does. Scribble in the test pad to see the pressure; the reading comes straight from
  macOS tablet events, so it needs no permission and works whatever the driver is doing.
  The curve needs the filter in [`PressureCurve/`](../PressureCurve); the section says so
  if it is missing.
- **Filtros** — the plugins installed in OpenTabletDriver, switched on and off. Calibration
  filters are labelled. Installing and removing plugins stays in OpenTabletDriver.

### Pen models

The pen selector at the top of **Caneta** is what the XP-Pen panel's pen dropdown was: a
named set of pen settings, mainly a pressure curve. The tablet cannot tell two pens apart
— see [docs/DRIVER.md](../docs/DRIVER.md#the-tablet-cannot-tell-two-pens-apart) — so you
pick the model you are holding.

A model holds the curve, the tip threshold, the pressure and tilt switches and the button
bindings. It holds no area mapping and no filters, so switching pens cannot disturb either.
A binding a model does not carry is left as it is.

Each model can carry a photo of the pen, with hotspots measured for the X3 Pro and the X3
Slim. The photos are XPPen's and are not in the repository — see
[`assets/pens/README.md`](../assets/pens/README.md); without them the page shows a placeholder.
The drawing on the page changes with the selected model, and the pen's tip, buttons and
eraser are clickable on the photo itself. Adding another pen means dropping a PNG with a
transparent background into `assets/pens/` and measuring its parts into
`PenArtwork.catalogue`; the tests check every hotspot actually lands on the pen.

Models live in `~/.config/xppen/pens.json`. A remote key can switch them without the window
opening — give it a *Comando avançado* action running:

```sh
"$HOME/Applications/Controle XP-Pen.app/Contents/MacOS/ACK05Configurator" --pen next
```

`--pen "<name>"` picks one by name, and `--list-pens` prints them with the active one
marked.

### Your calibration is guarded

The pen calibration lives inside a filter as a list of measured points, and nothing
regenerates it. A save is refused outright if any calibration filter would be dropped, or
come back holding less data than it had. Switching one off is allowed; losing the points
is not.

## Keeping your configuration safe

- Fields the editor does not know about are left in the file as they were.
- Before every save, the previous file is copied to `~/.config/ack05d/backups/`.
- If `config.json` changed outside the app since it was loaded, saving is refused until
  you reload, so edits made elsewhere are never overwritten.

The key numbering follows the layout documented by ack05d. Other hardware revisions of
the remote may number their keys differently.

Keys bound to plain Space follow the physical key — held while it is held — so they can
drive the temporary pan tool in drawing apps such as Clip Studio Paint. That behaviour is
in the driver in this repository, not in the upstream ack05d. Showing the battery needs
the driver's optional on-screen overlay to be installed.

## Build

From the repository root:

```sh
sh Configurator/build.sh
```

This builds `~/Applications/Controle XP-Pen.app` for Apple Silicon.

## Tests

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/Tests.swift Configurator/Store.swift \
  Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift -o /tmp/ack05-config-tests
/tmp/ack05-config-tests
```

They cover saving and reloading, preserving unknown fields, the backup, refusing an
invalid shortcut, refusing to overwrite an external edit, deleted bindings, wheel mode
identity across reordering, and removing every mode.

The DDC layer is tested separately, against a capability string captured from the panel,
so it needs no display attached:

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/DisplayTests.swift \
  Configurator/DDCProtocol.swift -o /tmp/ack05-display-tests
/tmp/ack05-display-tests
```

They cover request framing and checksums, reply parsing including the panel's error
result, the offset-addressed chunking of the capability string, parsing nested value
lists out of it, and preset naming for undocumented values.


The driver settings and the pressure curve are tested without OpenTabletDriver installed:

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/OTDTests.swift \\
  Configurator/OTDDocument.swift Configurator/PressureCurve.swift -o /tmp/ack05-driver-tests
/tmp/ack05-driver-tests
```

They cover editing the settings file without disturbing keys the app does not know,\ncentred areas, filter settings, the calibration guard refusing a destructive save, parsing\nthe console client's output, and the pressure curve matching the values the C# filter\nprints for the same points.
